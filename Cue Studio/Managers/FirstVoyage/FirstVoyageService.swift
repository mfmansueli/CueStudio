//
//  FirstVoyageService.swift
//  Cue Studio
//

import Foundation

/// The first voyage: the guide that walks a new creator from their first script to their first video shared, in six steps (prepare a
/// script, practice, record, pick the best take, polish, share). No card: one tip at a time, the next step's, where it helps (above the
/// dock on Scripts, above the tab bar on Takes, and in the place each step happens). A step done is shown done in its own tip, in place
/// (`VoyageInPlaceTip`); no toast tells it. The steps are read from what the creator has (`VoyageProgress`); this keeps only the
/// voyage's own marks, on this iPhone.
///
/// Only for creators who haven't shared a video yet: one who had (before the guide existed) never sees it. ✕ on a tip puts that step's
/// tip away for the session; it comes back next time while the step is still ahead (Polish, optional, takes ✕ as Skip: for good; Share,
/// the last step, takes it as Hide guide: a creator who isn't posting now had it back every launch, with nothing after it to guide). A
/// step whose tip was seen in its place this session doesn't float again on Scripts or Takes, nor does Share once the creator left the
/// video's networks for later (Post later, or ✕ on Continue posting): the queue's own card and reminder bring it back. "Hide guide" puts
/// the voyage away until Settings › Personalize brings it back, and the first video shared ends it.
@MainActor
@Observable
final class FirstVoyageService {
    private(set) var marks: VoyageMarks
    /// The steps whose tip was closed with ✕ this session.
    private(set) var closedThisSession: Set<VoyageStep> = []
    /// The steps whose tip was seen in the place the step happens this session: they don't float again.
    private(set) var seenInPlaceThisSession: Set<VoyageStep> = []

    /// Where a measured moment goes (Analytics, only with "Help improve Cue" on; set by `AppServices`).
    @ObservationIgnored var report: (VoyageTelemetryEvent) -> Void = { _ in }

    private let library: ScriptLibraryService
    private let takes: TakeLibraryService
    private let milestones: MilestoneService
    /// The "Share to universe" queues: a video whose networks wait for later is a share already planned. Nil in tests that don't need it.
    private let shareQueue: ShareQueueService?
    private let defaults: UserDefaults
    /// UI tests leave the guide off unless they ask for it (`-uiTestVoyage`); nothing is saved then.
    private let isEnabled: Bool
    /// The tips already counted as shown this session, so a screen drawn again isn't counted twice.
    @ObservationIgnored private var shownThisSession: Set<String> = []

    init(
        library: ScriptLibraryService, takes: TakeLibraryService, milestones: MilestoneService, shareQueue: ShareQueueService? = nil,
        defaults: UserDefaults = .standard, isEnabled: Bool = true
    ) {
        self.library = library
        self.takes = takes
        self.milestones = milestones
        self.shareQueue = shareQueue
        self.defaults = defaults
        self.isEnabled = isEnabled
        guard isEnabled else {
            marks = VoyageMarks(stage: .notNeeded)
            return
        }
        if let data = defaults.data(forKey: DefaultsKey.firstVoyage), let saved = try? JSONDecoder().decode(VoyageMarks.self, from: data) {
            marks = saved
        } else {
            // Decided once: a creator who has already shared a video doesn't need the way there.
            marks = VoyageMarks(stage: milestones.shares > 0 ? .notNeeded : .active)
            persist()
        }
    }

    // MARK: - Reading

    var progress: VoyageProgress {
        VoyageProgress(
            scripts: library.scripts.count, takes: takes.takes, shares: milestones.shares, marks: marks, script: { [library] in library.script(id: $0) }
        )
    }

    var isActive: Bool { marks.stage == .active }

    /// The step a tip is about shows its tip: it is next, and its tip wasn't closed this session.
    func showsTip(for step: VoyageStep) -> Bool {
        isActive && progress.current == step && !closedThisSession.contains(step)
    }

    /// The step whose tip shows above the dock (Scripts) or the tab bar (Takes), if any: never one already seen in its place, nor Share
    /// while a video's networks wait for later (its tip still shows in Share to universe, where the post happens).
    var floatingStep: VoyageStep? {
        guard let step = progress.current, showsTip(for: step), !seenInPlaceThisSession.contains(step) else { return nil }
        if step == .share, sharesLeftForLater { return nil }
        return step
    }

    /// The creator left a video's networks for later ("Post later", or ✕ on Continue posting): sharing is planned, not forgotten.
    private var sharesLeftForLater: Bool {
        shareQueue?.queues.contains { !$0.later.isEmpty } ?? false
    }

    /// The tip on Cue's first draft, once: right after the first script Cue drafts, before the first take.
    func showsDraftTip(isCueDraft: Bool) -> Bool {
        guard isActive, isCueDraft, !marks.sawDraftTip, let current = progress.current else { return false }
        return current == .practice || current == .record
    }

    /// The steps done that haven't been counted as done yet, in order.
    var stepsToAnnounce: [VoyageStep] {
        let done = progress.done
        return VoyageStep.allCases.filter { done.contains($0) && !marks.announced.contains($0) }
    }

    /// Settings › Personalize offers the guide while it can still help: on, or hidden.
    var canBeTurnedOn: Bool { marks.stage == .active || marks.stage == .hidden }

    // MARK: - Changing

    /// The teleprompter played a script.
    func markPracticed() {
        guard !marks.practiced else { return }
        update { $0.practiced = true }
    }

    /// "Skip" on Polish it.
    func skipPolish(at place: VoyageTipPlace) {
        report(.step(.polish, .acted, at: place))
        update { $0.skippedPolish = true }
    }

    /// The editor shows the video polished (captions on, or a Clean Up cut), saved with Done or only in its draft.
    func markPolished() {
        guard !marks.polished else { return }
        update { $0.polished = true }
    }

    /// A tip came into view (counted once per session and place). In the step's own place, it won't float again this session.
    func tipShown(_ step: VoyageStep, at place: VoyageTipPlace) {
        if place.isInPlace { seenInPlaceThisSession.insert(step) }
        guard isEnabled, shownThisSession.insert("\(step.rawValue).\(place.rawValue)").inserted else { return }
        report(.step(step, .shown, at: place))
    }

    /// A tip's button was tapped.
    func tipActed(_ step: VoyageStep, at place: VoyageTipPlace) {
        report(.step(step, .acted, at: place))
    }

    /// ✕ on a step's tip: away until the next session. Polish, optional, is put away for good (as Skip). Share, the last step, hides the
    /// guide (as Hide guide): nothing comes after it, and Settings › Personalize brings it back; the place says so with
    /// Undo (`ToastService.showGuideHidden`).
    func closeTip(_ step: VoyageStep, at place: VoyageTipPlace) {
        report(.step(step, .closed, at: place))
        closedThisSession.insert(step)
        if step == .polish { update { $0.skippedPolish = true } }
        if step == VoyageStep.allCases.last, isActive { update { $0.stage = .hidden } }
    }

    /// Put away by a ✕ on Share's tip, Hide guide or Settings, and not ended.
    var isHidden: Bool { marks.stage == .hidden }

    /// Undo of the ✕ on Share's tip: the guide and that tip are back as they were. Nothing (false) once the guide isn't hidden any more:
    /// ended by a first share, started over by "Delete my Cue data", or already back on from Settings.
    @discardableResult
    func undoHiding() -> Bool {
        guard isHidden else { return false }
        closedThisSession.remove(.share)
        update { $0.stage = .active }
        return true
    }

    /// The first draft's tip came into view.
    func draftTipShown() {
        guard isEnabled, shownThisSession.insert("draft").inserted else { return }
        report(.draft(.shown))
    }

    /// The first draft's tip was read: "Edit" (`acted`) or ✕. It doesn't come back.
    func finishDraftTip(acted: Bool) {
        report(.draft(acted ? .acted : .closed))
        update { $0.sawDraftTip = true }
    }

    /// The steps done since the last time are counted (measured once each); the first video shared ends the voyage. Nothing is said:
    /// the tip in place shows its step done, and the send-off tells the first share.
    func noteStepsDone() {
        let steps = stepsToAnnounce
        // A guide put away (Hide guide, or ✕ on Share, the last step) still ends with the first video shared: left hidden, Settings ›
        // Personalize kept offering a voyage already over, and the share was never measured.
        guard isActive || (marks.stage == .hidden && steps.contains(.share)), !steps.isEmpty else { return }
        for step in steps { report(.step(step, .stepDone)) }
        update {
            $0.announced.formUnion(steps)
            if steps.contains(.share) { $0.stage = .finished }
        }
    }

    /// "Hide guide" (off), or Settings › Personalize bringing it back (on, with every tip back too).
    func setOn(_ isOn: Bool) {
        guard canBeTurnedOn else { return }
        if isOn {
            closedThisSession = []
            seenInPlaceThisSession = []
        }
        update { $0.stage = isOn ? .active : .hidden }
    }

    /// "Delete my Cue data": the voyage starts over (unless videos shared before stay counted).
    func reset() {
        guard isEnabled else { return }
        closedThisSession = []
        seenInPlaceThisSession = []
        marks = VoyageMarks(stage: milestones.shares > 0 ? .notNeeded : .active)
        persist()
    }

    private func update(_ change: (inout VoyageMarks) -> Void) {
        guard isEnabled else { return }
        var next = marks
        change(&next)
        guard next != marks else { return }
        marks = next
        persist()
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(marks), forKey: DefaultsKey.firstVoyage)
    }
}
