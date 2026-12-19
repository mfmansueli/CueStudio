//
//  ShareFlow.swift
//  Cue Studio
//

import Foundation
import UIKit

/// "Share to universe" (8.1), from the networks to the last "Posted on {network}?": pick the networks, export once (and save to Photos when asked),
/// then take them one at a time, each by its route (`ShareRoute`): the system share sheet, or the app opened with the video (Instagram's Reels
/// composer). Cue only knows what the creator tells it: whatever the route, it asks "Posted on {network}?" as the creator comes back, and **Yes, it's
/// live** is what makes a network posted, and what lights its planet.
@MainActor
@Observable
final class ShareFlow {
    /// How many times the explanation of the queue is shown (with two or more networks).
    static let explainerTimes = 2

    var step: ShareFlowStep?
    /// The networks picked, in the order they will be posted.
    private(set) var picked: [ShareDestination] = []
    var alsoSavesToPhotos = true
    private(set) var isStarting = false
    /// The caption on the pasteboard for this step; the creator can edit it.
    var caption = ""
    /// The networks the creator said were live, in this run of the queue (the queue itself goes once all are posted).
    private(set) var live: [ShareDestination] = []
    /// The network whose app has the video now, until the creator answers "Posted on {network}?" (or it came back unsent). Its hand-off may
    /// take the post text along (`TakeReviewViewModel.queueCaption`), and nothing else may write the pasteboard meanwhile.
    private(set) var handing: ShareDestination?

    /// The file the networks share.
    private(set) var video: ExportedVideo?
    /// All the networks are done: the send-off plays.
    @ObservationIgnored var onFinished: (ExportedVideo, [ShareDestination]) -> Void = { _, _ in }
    /// "Edit first": the review opens the editor.
    @ObservationIgnored var onEditFirst: () -> Void = {}
    /// The pasteboard (a test swaps it).
    @ObservationIgnored var copies: (String) -> Void = { UIPasteboard.general.string = $0 }
    /// How long a sheet takes to leave before another presentation can come up (a test sets it to zero).
    @ObservationIgnored var settle: Duration = .milliseconds(500)

    private let review: TakeReviewViewModel
    private let queues: ShareQueueService
    private let milestones: MilestoneService
    private let library: ScriptLibraryService
    private let defaults: UserDefaults
    private let toast: ToastService

    init(
        review: TakeReviewViewModel, queues: ShareQueueService, milestones: MilestoneService, library: ScriptLibraryService,
        defaults: UserDefaults, toast: ToastService
    ) {
        self.review = review
        self.queues = queues
        self.milestones = milestones
        self.library = library
        self.defaults = defaults
        self.toast = toast
        // The first video ever shared isn't copied into Photos unless asked: one export, counted when the post happens, not a second copy
        // the creator didn't choose. From then on, the switch starts on as before.
        alsoSavesToPhotos = milestones.shares > 0
        review.queueInterceptor = { [weak self] destination, result in self?.handoffEnded(for: destination, result: result) ?? false }
        review.queueCaption = { [weak self] in self?.handing == nil ? nil : self?.caption }
        review.queueOperation = { [weak self] in self?.queue?.operationID }
        review.queueResumes = { [weak self] in await self?.start() }
    }

    // MARK: - Reading

    var queue: ShareQueue? { queues.queue(forTake: review.takeID) }

    /// The queue's current network and where it stands, for the step.
    var current: ShareQueueItem? { queue?.current }

    var canStart: Bool { !picked.isEmpty && !isStarting }

    /// The explanation's networks: only those left to post. A network already live isn't explained again, nor started with, and one still left
    /// for later from before waits for its own turn.
    var explainerNetworks: [ShareDestination] { queue?.items.filter { $0.state == .pending }.map(\.network) ?? [] }

    func isPicked(_ network: ShareDestination) -> Bool { picked.contains(network) }

    /// Photos refused the queue's copy: the step shows the Photos card, as Save does, until it is closed or a save works.
    var photosAreOff: Bool { review.photosDenied }

    func closePhotosNotice() { review.photosDenied = false }

    /// "Share to 3 networks", "Share to TikTok", or "Pick a network".
    var startTitle: String {
        switch picked.count {
        case 0: String(localized: "Pick a network")
        case 1: String(localized: "Share to \(picked[0].platform.label)")
        default: String(localized: "Share to \(picked.count) networks")
        }
    }

    /// Under the button: what it costs. Nil when it costs nothing to say.
    var costLine: (text: String, isWarning: Bool)? {
        guard let video else { return nil }
        guard let left = review.exportsLeft else { return (String(localized: "Pro · unlimited exports"), false) }
        // Started again, a queue that already counted carries its count to the file the networks get (an edit made inside it, SHARING.md §1.1).
        if review.isCounted(video) || review.queueStartCostsNothing { return (String(localized: "This video's export is already counted"), false) }
        if left == 0 { return (String(localized: "No free exports left · see Pro"), true) }
        return (String(localized: "Uses 1 free export · \(left - 1) left after this"), false)
    }

    // MARK: - The networks

    /// The networks sheet over "Ready to travel": the one the script is for is already ticked.
    func openPicker(with video: ExportedVideo) {
        // A part of a video whose parts are apart never goes out alone: the review says so and opens the editor.
        guard !review.refusesAPart() else { return }
        self.video = video
        // Back to a video half posted, the networks still waiting (left for later or paused) come ticked: they are what the creator came for,
        // and the script's network may already be live.
        let waiting = queue?.items.filter { $0.state != .posted }.map(\.network).filter(ShareNetworkLine.networks.contains) ?? []
        if picked.isEmpty, !waiting.isEmpty {
            picked = waiting
        } else if picked.isEmpty, let platform = video.take.platform {
            let network = ShareDestination(platform)
            if ShareNetworkLine.networks.contains(network) { picked = [network] }
        }
        step = .picker
    }

    /// "Other apps", the last row of the networks: the system share sheet with the same file, for AirDrop, Messages, Files or any app that isn't
    /// one of the networks (it was the share icon on Ready to travel until the owner's 17/12/2026). The networks close first, so the sheet comes
    /// up over Ready to travel and leaves the creator there, as the icon did; it counts, and asks for Pro with none left, as the icon did
    /// (`TakeReviewViewModel.share(_:)`). The networks picked stay picked.
    func shareToOtherApps() async {
        guard let video else { return }
        step = nil
        try? await Task.sleep(for: settle)
        review.share(video)
    }

    func toggle(_ network: ShareDestination) {
        if let index = picked.firstIndex(of: network) { picked.remove(at: index) } else { picked.append(network) }
    }

    /// "Share to 3 networks": one export for all of them, then the first one's step (after the explanation, the first times).
    func start() async {
        guard canStart else { return }
        // Every network picked is already live on this video, and the queue still keeps others for later: nothing would open, so nothing is made
        // (no second copy in Photos) and Cue says why, instead of "Saved · continue anytime" for a share that never started.
        if let queue, picked.allSatisfy(queue.posted.contains) {
            step = nil
            toast.show(String(localized: "Already shared on the networks you chose"))
            return
        }
        isStarting = true
        defer { isStarting = false }
        guard let prepared = await review.prepare(alsoSavingToPhotos: alsoSavesToPhotos, continuing: queue?.operationID) else {
            // The free exports are gone ("Your video is ready" is up) or it failed: the networks stay picked, and a failure's card (with Try
            // again) waits on the review, which the picker leaves for.
            if review.exportFailure != nil { step = nil }
            return
        }
        video = prepared
        guard let take = review.take else { return }
        queues.begin(takeID: take.id, operationID: prepared.operationID, title: take.scriptTitle, networks: picked)
        live = []
        if picked.count >= 2, defaults.integer(forKey: DefaultsKey.queueExplainerShown) < Self.explainerTimes {
            step = .explainer
        } else {
            openCurrent()
        }
    }

    func finishExplainer() {
        defaults.set(defaults.integer(forKey: DefaultsKey.queueExplainerShown) + 1, forKey: DefaultsKey.queueExplainerShown)
        openCurrent()
    }

    // MARK: - A network's turn

    private func openCurrent() {
        guard let current else { return finish() }
        caption = review.postCaption
        copy()
        step = .step(current.network)
    }

    /// How Send gets the video to `network`, for its step to say: with the post text as the step has it now, edited or cleared, which is the
    /// text Send will hand over (`queueCaption`), so the step never describes a route Send won't take.
    func route(for network: ShareDestination) -> ShareRoute { review.route(for: network, postText: caption) }

    /// "Caption copied" and "Copy again". A video with no post text copies nothing: the creator's pasteboard stays as it was.
    func copy() {
        guard !caption.isEmpty else { return }
        copies(caption)
    }

    /// "Send to TikTok": the share sheet with the file, or the app opened with it (`ShareRoute`); the step closes first, and the flow comes back
    /// when the hand-off ends.
    func send(to network: ShareDestination) async {
        guard let video else { return }
        copy()
        handing = network
        step = nil
        try? await Task.sleep(for: settle)
        await review.send(video, to: network)
    }

    /// The hand-off of a queue's network ended, whatever its route. One that left Cue asks "Posted on {network}?": the sheet is up when the
    /// creator comes back (◀ Cue Studio) from the app. One that went to AirDrop, Files or Messages, was cancelled, or failed goes back to the step
    /// (the review says a failure).
    private func handoffEnded(for network: ShareDestination, result: ShareHandoffResult) -> Bool {
        guard let queue, queue.current?.network == network else { return false }
        if result != .handedOff { handing = nil }
        // Saved with the queue: if iOS ends Cue while the creator is in the app, Continue asks again rather than offering Send.
        if result == .handedOff { queues.handOff(takeID: queue.takeID, network: network) }
        Task { @MainActor in
            try? await Task.sleep(for: settle)
            switch result {
            case .handedOff:
                step = .confirm(network)
            case .elsewhere:
                step = .step(network)
                toast.show(String(localized: "Shared · \(network.platform.label) still waits"))
            case .cancelled, .failed:
                step = .step(network)
            }
        }
        return true
    }

    /// "Yes, it's live": the network is posted, its planet lights, and the next one comes up.
    func confirmLive(_ network: ShareDestination) {
        guard let take = review.take else { return }
        let topic = library.script(id: take.scriptID)?.topic
        // The milestone it reaches is told by the send-off (`MilestoneService.dueMilestone`), once the queue is done.
        milestones.recordShare(of: take.id, platform: network.platform, topic: topic)
        // An app only opened leaves no delivery: without this the video stayed in Ready to post with its post live. Only the take's flag: the
        // ledger counts no export and no free one is spent.
        review.takes.markExported(take.id)
        handing = nil
        if !live.contains(network) { live.append(network) }
        queues.markPosted(takeID: take.id, network: network)
        advance()
    }

    /// "Not yet": back to its step, where it can be sent again or left for later.
    func notYet(_ network: ShareDestination) {
        handing = nil
        queues.handOff(takeID: review.takeID, network: nil)
        step = .step(network)
    }

    /// "Post later": this network waits, the next one comes up.
    func postLater(_ network: ShareDestination) {
        handing = nil
        queues.postLater(takeID: review.takeID, network: network)
        advance()
    }

    /// ✕ or a swipe down: the queue pauses where it is. The current network stays next, and the Continue posting card brings it back (on the review
    /// once "Ready to travel" closes, on Scripts and Takes, and in the notification a day later).
    func close() {
        handing = nil
        guard let queue else { step = nil; return }
        if queue.handedOff != nil { queues.handOff(takeID: queue.takeID, network: nil) }
        step = nil
        toast.show(String(localized: "Saved · continue anytime"))
    }

    func editFirst() {
        step = nil
        onEditFirst()
    }

    /// The sheet went away. Only the creator's swipe down pauses the queue (`close`): when Cue took the sheet away itself (Send,
    /// Edit first, the last network), the step is already gone, and the system's word of it, which an iPhone gives as the sheet finishes
    /// leaving, changes nothing.
    func sheetDismissed() {
        guard let step else { return }
        if step == .picker || queue == nil { self.step = nil } else { close() }
    }

    private func advance() {
        if current != nil { openCurrent() } else { finish() }
    }

    /// Nothing is waiting: the send-off for the networks that went live (or just a toast when none did).
    private func finish() {
        step = nil
        guard let video else { return }
        guard !live.isEmpty else {
            toast.show(String(localized: "Saved · continue anytime"))
            return
        }
        onFinished(video, live)
    }

    // MARK: - Later and the card

    /// "POST TO LINKEDIN LATER" and "Continue": the network that waits comes up as the current one. The file is made again when the system cleared it.
    func resume(_ network: ShareDestination? = nil) async {
        guard let queue else { return }
        let target = network ?? queue.current?.network ?? queue.later.first?.network
        guard let target else { return }
        live = queue.posted
        if queue.current?.network != target { queues.resume(takeID: queue.takeID, network: target) }
        await review.render(continuing: queue.operationID)
        guard case .readyToTravel(let rendered)? = review.celebration else { return }
        video = rendered
        caption = review.postCaption
        // Its app took the video and the question was never answered (iOS ended Cue meanwhile): the question comes back, not Send.
        if queue.handedOff == target {
            step = .confirm(target)
            return
        }
        step = .step(target)
        copy()
    }
}
