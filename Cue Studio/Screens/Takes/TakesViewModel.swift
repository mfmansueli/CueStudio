//
//  TakesViewModel.swift
//  Cue Studio
//

import Foundation
import PhotosUI
import SwiftUI

/// The Takes library: videos (takes grouped by script and the network they were recorded for, `TakeVideoKey`, each at the stage its takes
/// put it in) filtered by that network, in two halves (`TakeShelves`): To finish, by moment, and Finished, by date; and a search over both.
@MainActor
@Observable
final class TakesViewModel {
    var filter = TakeLibraryFilter()
    /// To finish or Finished.
    var shelf: TakeShelf = .toFinish
    /// List or grid: how many videos a moment draws depends on it (`TakeLayout.shownPerMoment`).
    var layout: TakeLayout
    /// The search field's text: while it has some, the results of both halves replace the half picked.
    var query = ""
    /// A moment (or Waiting over a month) open on its own screen.
    var focus: TakesFocus?
    /// The video a reminder brought the creator to, or the one just starred, lit for a moment where it is drawn (`TakesCollection` brings it into view).
    private(set) var litVideoID: String?
    @ObservationIgnored private var unlight: Task<Void, Never>?
    /// How long the video stays lit: as long as the Logbook's idea that lands.
    static let litDuration: Duration = .seconds(1.4)

    /// Why the half picked has nothing to show.
    enum Emptiness: Equatable {
        /// Every video is finished.
        case nothingToFinish
        /// Nothing saved or shared.
        case nothingShared
        /// The network chip leaves nothing in this half.
        case network(Platform)
        /// The yellow chip leaves nothing in this half.
        case scope
        /// No title holds the words searched.
        case search
    }
    /// Bumped when the tab shows again: an edit left open in the editor changes a stage without
    /// touching the takes.
    private(set) var editRevision = 0
    /// "{YEAR} · SHARED ✕": Takes opened from "Your universe" (a planet's "See in Takes ›", a theme): only the videos shared in that year, on that
    /// network or of that theme; or "MORNING ROUTINE ✕", a script's takes. The pipeline and UP NEXT count inside it too.
    private(set) var scope: TakesRequest?
    @ObservationIgnored private var scopeTakeIDs: Set<UUID> = []

    private let takes: TakeLibraryService
    private let drafts: QuickEditDraftStoring
    private let presentation: PresentationService
    private let toast: ToastService
    private let now: () -> Date
    private let importer: TakeVideoImporting
    /// A video from Photos is being copied in to edit.
    private(set) var isImporting = false
    /// The video whose card carries the first star, once Takes lit it (D4): it stays there until Cue closes.
    private(set) var firstStarVideoID: String?
    private let onboarding: OnboardingService?
    private let guidance: GuidanceGate?
    /// The scripts as they are now: a video in parts is read against them, as the review and the reminders read it.
    private let library: ScriptLibraryService?
    /// How each finished video went out.
    private let finishes: TakeFinishService?

    init(
        takes: TakeLibraryService, drafts: QuickEditDraftStoring,
        presentation: PresentationService, toast: ToastService, importer: TakeVideoImporting? = nil,
        onboarding: OnboardingService? = nil, guidance: GuidanceGate? = nil, library: ScriptLibraryService? = nil,
        finishes: TakeFinishService? = nil, layout: TakeLayout = .standard, now: @escaping () -> Date = Date.init
    ) {
        self.takes = takes
        self.drafts = drafts
        self.presentation = presentation
        self.toast = toast
        self.importer = importer ?? TakeVideoImporter()
        self.onboarding = onboarding
        self.guidance = guidance
        self.library = library
        self.finishes = finishes
        self.layout = layout
        self.now = now
    }

    // MARK: - Importing

    /// "Import video": a video from Photos becomes a video of its own here, marked imported (never a take of the teleprompter),
    /// and opens straight in the editor. One that can't come in leaves nothing of its copy behind, and says the iPhone is full only when that
    /// is what stopped it.
    func importVideo(_ item: PhotosPickerItem) async {
        await bringIn { [importer] in try await importer.importVideo(item) { _ in } }
    }

    /// A video dropped on Takes (from Files, Photos or the Finder beside Cue), already copied by the drop: in as "Import video" brings one.
    /// Only the first of several comes in; one arriving while another comes in goes.
    func importDropped(_ movies: [PickedMovie]) async {
        guard let first = movies.first else { return }
        movies.dropFirst().forEach { EditMediaFiles.discardPartial($0.url) }
        guard !isImporting else {
            EditMediaFiles.discardPartial(first.url)
            return
        }
        await bringIn { [importer] in try await importer.readVideo(copiedTo: first.url) }
    }

    private func bringIn(_ load: () async throws -> ImportedTakeVideo) async {
        guard !isImporting else { return }
        isImporting = true
        // The ring turns while the video comes in; the review it opens in (or why it couldn't) ends it.
        let work = toast.showWorking(String(localized: "Importing…"))
        defer {
            isImporting = false
            toast.endWorking(work)
        }
        do {
            let video = try await load()
            let take: Take
            do {
                take = try takes.importVideo(
                    fileAt: video.url, duration: video.duration, uprightSize: video.uprightSize, frameRate: video.frameRate
                )
            } catch {
                // The library couldn't take it in (given back where it was copied): this attempt's copy goes.
                EditMediaFiles.discardPartial(video.url)
                throw error
            }
            refresh()
            presentation.openReview(of: take, then: .edit)
        } catch is CancellationError {
            // Stopped: nothing to say.
        } catch {
            let message = EditorErrorMessage.isOutOfSpace(error) ? EditorErrorMessage.outOfSpace : String(localized: "Can't import this video")
            toast.showResult(message, kind: .problem, ending: work)
        }
    }

    // MARK: - Reading

    /// Every video, newest first, with its stage.
    var allVideos: [TakeVideo] {
        _ = editRevision
        return TakeLibraryFilter.videos(
            from: takes.takes, hasDraft: { [drafts] in drafts.hasDraft(for: $0) }, script: { [library] in library?.script(id: $0) },
            draftSeen: { [weak self] in self?.partsSeenInDraft(of: $0) }, finish: { [finishes] in finishes?.finish(of: $0) }
        )
    }

    /// What the edit left open on `takeID` has offered of its video's parts (its draft's `TakeEdit.partsSeen`), read once per save of the
    /// draft: Takes draws its videos often, and a draft is a file to decode.
    private func partsSeenInDraft(of takeID: UUID) -> [UUID]? {
        let savedAt = drafts.savedAt(for: takeID)
        if let known = draftPartsSeen[takeID], known.savedAt == savedAt { return known.seen }
        let seen = drafts.draft(for: takeID)?.edit.partsSeen
        draftPartsSeen[takeID] = (savedAt, seen)
        return seen
    }

    @ObservationIgnored private var draftPartsSeen: [UUID: (savedAt: Date?, seen: [UUID]?)] = [:]

    /// Both halves of what the network chip and the yellow chip leave. Kept until the takes, an edit, an export, a confirmed post, a filter,
    /// the layout or the day change: the screen asks several times a frame.
    var shelves: TakeShelves {
        let key = ShelvesKey(
            takes: takes.takes, revision: editRevision, finishRevision: finishes?.revision ?? 0, layout: layout,
            filter: filter, isScoped: scope != nil, scope: scopeTakeIDs,
            day: Calendar.current.startOfDay(for: now())
        )
        if let shelvesCache, shelvesCache.key == key { return shelvesCache.shelves }
        let shelves = TakeShelves(videos: filter.apply(to: scopedVideos), now: now(), layout: layout) { [drafts] video in
            video.lastActivity { drafts.savedAt(for: $0) }
        }
        shelvesCache = (key, shelves)
        return shelves
    }

    private struct ShelvesKey: Equatable {
        let takes: [Take]
        let revision: Int
        let finishRevision: Int
        let layout: TakeLayout
        let filter: TakeLibraryFilter
        let isScoped: Bool
        let scope: Set<UUID>
        let day: Date
    }

    @ObservationIgnored private var shelvesCache: (key: ShelvesKey, shelves: TakeShelves)?

    /// What the screen draws: the search's results while it has a query, else the half picked.
    var blocks: [TakesBlock] {
        let shelves = shelves
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return shelves.searchBlocks(query) }
        return shelf == .toFinish ? shelves.toFinishBlocks : shelves.sharedBlocks
    }

    func blocks(for focus: TakesFocus) -> [TakesBlock] {
        shelves.blocks(for: focus)
    }

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Nil while something shows.
    var emptiness: Emptiness? {
        guard blocks.isEmpty else { return nil }
        if isSearching { return .search }
        if let platform = filter.platform { return .network(platform) }
        if scope != nil { return .scope }
        return shelf == .toFinish ? .nothingToFinish : .nothingShared
    }

    /// The videos with a take that was shared inside the scope (all of them without one).
    private var scopedVideos: [TakeVideo] {
        guard scope != nil else { return allVideos }
        return allVideos.filter { video in video.takes.contains { scopeTakeIDs.contains($0.id) } }
    }

    var isEmpty: Bool { takes.takes.isEmpty }

    /// The platform chips: All, then each network a video was recorded for (`Take.platform`, never where it was posted), none for a network
    /// with no videos (the owner, 30/10/2026); the chosen one keeps its chip while it is chosen.
    var platformOptions: [Platform?] {
        let used = Set(takes.takes.compactMap(\.platform))
        return [nil] + Platform.allCases.filter { used.contains($0) || filter.platform == $0 }
    }

    // MARK: - The first star

    /// The first star waiting for Takes (its review was left without a confirmed post) lights on that video's card, when the card is in the
    /// list on screen: it counts as told then, and as a celebration for the gate (`GuidanceGate`). Returns whether it lit now. A take deleted
    /// since lets the star wait, untold, for the next review left.
    @discardableResult
    func lightFirstStar() -> Bool {
        guard firstStarVideoID == nil, let onboarding, let takeID = onboarding.firstStarWaitingTake else { return false }
        guard takes.takes.contains(where: { $0.id == takeID }) else {
            onboarding.dropWaitingFirstStar()
            return false
        }
        guard let video = blocks.flatMap(\.videos).first(where: { video in video.takes.contains { $0.id == takeID } }) else { return false }
        firstStarVideoID = video.id
        onboarding.markFirstStarShown()
        guidance?.celebrated()
        return true
    }

    // MARK: - Actions

    func refresh() {
        editRevision += 1
    }

    /// A request from "Your universe" or a script's "×3 ›": the chip goes first and the network filter and the search are cleared; a planet's
    /// videos are shared, so Takes shows Finished, and a script's show To finish (each the other half when its own is empty). A planet's
    /// request names where the videos were posted, which is the scope's own (a Reels video posted on TikTok is on the TikTok planet): it never
    /// picks a network chip, which files videos by the network they were recorded for and would hide it.
    func apply(_ request: TakesRequest, sharedVideos: [UniverseVideo]) {
        scope = request
        if let script = request.script {
            scopeTakeIDs = Set(takes.takes(for: script.id).map(\.id))
        } else {
            scopeTakeIDs = request.matching(sharedVideos)
        }
        filter.platform = nil
        query = ""
        focus = nil
        let preferred: TakeShelf = request.script != nil ? .toFinish : .shared
        let other: TakeShelf = preferred == .toFinish ? .shared : .toFinish
        let shelves = shelves
        shelf = shelves.count(of: preferred) == 0 && shelves.count(of: other) > 0 ? other : preferred
    }

    /// A reminder set from Takes: the half that holds its video (To finish while it waits for work, Finished once it went out), its moment's
    /// own screen when To finish doesn't draw it there (past the ones it draws, or waiting over a month), and the video lit for a moment. The search
    /// goes; the network and yellow chips stay unless they hide it. A take that is gone opens To finish, nothing lit.
    func land(_ landing: TakesLanding) {
        unlight?.cancel()
        litVideoID = nil
        guard !landing.isAfterStar else { return landAfterStar(on: landing.takeID) }
        query = ""
        guard let takeID = landing.takeID, let video = allVideos.first(where: { $0.takes.contains { $0.id == takeID } }) else {
            shelf = .toFinish
            focus = nil
            return
        }
        if shelves.place(of: video.id) == nil { showEverything() }
        guard let place = shelves.place(of: video.id) else { return }
        shelf = place.shelf
        focus = place.focus
        light(video, for: Self.litDuration)
    }

    /// The star just given, or taken off: the list goes to the video where it is now, at the top of its section, and lights it. A search, the
    /// network chips and a moment's own screen stay as the creator had them: a video that left them isn't chased (the toast said where it
    /// is), so picking one after another in "Pick a take" goes on there.
    private func landAfterStar(on takeID: UUID?) {
        guard let takeID, let video = allVideos.first(where: { $0.takes.contains { $0.id == takeID } }) else { return }
        if !isSearching, focus == nil, let place = shelves.place(of: video.id), place.focus == nil { shelf = place.shelf }
        let shown = focus.map { blocks(for: $0) } ?? blocks
        guard shown.contains(where: { $0.videos.contains { $0.id == video.id } }) else { return }
        // The review is still leaving the screen as the list lights it.
        light(video, for: Self.litDuration + .milliseconds(500))
    }

    private func light(_ video: TakeVideo, for duration: Duration) {
        litVideoID = video.id
        unlight = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.litVideoID = nil
        }
    }

    /// ✕ on the chip: every video again.
    func clearScope() {
        scope = nil
        scopeTakeIDs = []
    }

    /// The way out of an empty half: every network, and every video again.
    func showEverything() {
        clearScope()
        filter = TakeLibraryFilter()
    }

    /// The tag's step, straight there: Pick best, the edit (a draft that has the parts together opens as it was left), Share (a video only
    /// saved too: what is left is to post it); a video in parts
    /// not put together opens on its review, whose "Edit video" puts them together.
    func step(_ video: TakeVideo) {
        let action: ReviewLaunchAction = switch video.stage {
        case .pick: .pickBest
        case .edit: .edit
        case .ready, .shared: .share
        }
        open(video, then: video.waitsToBePutTogether ? nil : action)
    }

    /// A video "In edit" (and its Edit) opens on the take whose edit is open, not on the best one, where a new edit would start.
    func open(_ video: TakeVideo, then action: ReviewLaunchAction? = nil) {
        let inEdit = action == .edit || video.stage == .edit ? drafts.takeInEdit(among: video.takes) : nil
        guard let take = inEdit ?? video.opening else { return }
        presentation.openReview(of: take, then: action)
    }

    /// The video again, from its script's top (a Retake on one take's review starts where that take did), into that video: an older card's
    /// takes never go to the script's newest video.
    func retake(_ video: TakeVideo) {
        let take = video.best
        presentation.openPrompter(
            scriptID: take?.scriptID, mode: .selfie, platform: video.platform, startsAtTheTop: true, video: take?.videoKey.video
        )
    }

    /// A video in parts, from where its own takes stopped (the recorder puts the text at what is missing), even on an older card.
    func recordWhatsLeft(_ video: TakeVideo) {
        let take = video.best
        presentation.openPrompter(scriptID: take?.scriptID, mode: .selfie, platform: video.platform, video: take?.videoKey.video)
    }

    /// Mark as best on a video with one take: with several, the creator picks on "Pick your best take" (the menu's Pick a take), never the
    /// newest unseen.
    func markBest(_ video: TakeVideo) {
        guard let best = video.best, !best.isBest else { return }
        BestTakeMarking(takes: takes, drafts: drafts, toast: toast, script: { [library] in library?.script(id: $0) }).mark(best.id)
        land(TakesLanding(takeID: best.id, isAfterStar: true))
    }

    /// Delete on a video: its takes go at once, with no question, and the toast's Undo brings them all back (`TakeDeletion`).
    func delete(_ video: TakeVideo) {
        TakeDeletion(takes: takes, toast: toast).delete(video.takes.map(\.id)) { count in
            count == 1 ? String(localized: "Video deleted") : String(localized: "Video deleted · \(count) takes")
        }
    }
}
