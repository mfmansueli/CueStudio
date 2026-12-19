//
//  EditDocument.swift
//  Cue Studio
//

import Foundation

/// The take's edit while Quick edit is open, with its undo steps: the one place the edit changes. What the creator decides
/// is an undo step (`changeEdit`, `change`, `commit`; a gesture, a panel's control or a sheet is one step, `beginChange` /
/// `endChange`), Undo
/// and Redo move between steps (`undo`, `redo`), and what listening found is laid on without one (`updateFindings`), as is what
/// Paste look remembers (`remember`). The
/// editor hears every change (`onChange`) and does the rest: the preview, the draft, the cover, letting go of what's gone.
@MainActor
@Observable
final class EditDocument {
    /// The recipe being edited.
    private(set) var edit: TakeEdit {
        didSet { onChange(oldValue) }
    }
    private(set) var history = EditHistory<EditSnapshot>()
    /// The take's edit when Quick edit opened: Done saves only when the edit differs, and files it names stay.
    private(set) var original: TakeEdit
    /// The undo step a gesture or a sheet started from (`beginChange`).
    @ObservationIgnored private(set) var changeBase: EditSnapshot?
    /// Who is still changing it: the step is taken when the last of them ends.
    @ObservationIgnored private(set) var changeOwners: Set<EditChangeOwner> = []
    /// Told after every change of the edit, with the edit before it.
    @ObservationIgnored var onChange: (_ previous: TakeEdit) -> Void = { _ in }

    init(_ edit: TakeEdit) {
        // Lines made outside the editor (the review, an export) and edits saved before say here what they were heard in, so an undo
        // step keeps it from the start.
        let known = edit.sayingWhatLinesWereHeardIn
        original = known
        self.edit = known
    }

    /// What Copy and Paste look remember (`RememberedLook`) isn't a change: copying alone saves nothing and asks for no draft.
    var hasUnsavedChanges: Bool { edit.forgettingRememberedLook != original.forgettingRememberedLook }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    /// What undo keeps of the edit: the timeline, the suggestions' decisions, what was added on top and the look a style sets.
    var snapshot: EditSnapshot { EditSnapshot(edit) }

    // MARK: - Opening

    /// The recording opened: the take's edit fits the file's own length, and a draft left behind that differs from it is
    /// picked up with its undo steps, taking in the captions the take was given while it waited (`withCaptionsHeardMeanwhile`). True when the
    /// draft was.
    @discardableResult
    func open(sourceDuration duration: TimeInterval, draft: QuickEditDraft?) -> Bool {
        original.timeline = original.timeline.fitted(toSourceDuration: duration)
        guard let draft, draft.edit.sayingWhatLinesWereHeardIn.forgettingRememberedLook != original.forgettingRememberedLook else {
            edit = original
            return false
        }
        var start = draft.edit
        start.captions = start.captions.map(CaptionRevision.withoutContinuation)
        start.timeline = start.timeline.fitted(toSourceDuration: duration)
        let caught = start.withCaptionsHeardMeanwhile(from: original)
        // Its undo steps leave those captions where they are (a step's nil lines leave the lines as they are), rather than taking them away.
        history = caught == start ? draft.history : draft.history.mapped { step in
            var step = step
            if step.captions?.isEmpty == true, step.captionChanges == nil { step.captions = nil }
            return step
        }
        edit = caught.sayingWhatLinesWereHeardIn
        return true
    }

    /// A video recorded in parts, put together as the editor opened (`QuickEditViewModel+VideoParts`): where the edit starts, before any
    /// undo step (Undo never takes the parts apart), and not saved yet, so Done or a draft keeps it.
    func startAssembled(_ assembled: TakeEdit) {
        assert(!history.canUndo && !history.canRedo && changeBase == nil, "A video is put together only as the editor opens")
        edit = assembled
    }

    /// Takes the editor offered (`TakeEdit.partsSeen`): never an undo step, and Undo leaves them seen.
    func see(_ takeIDs: [UUID]) {
        let seen = edit.partsSeen ?? []
        let new = takeIDs.filter { !seen.contains($0) }
        guard !new.isEmpty else { return }
        var changed = edit
        changed.partsSeen = seen + new
        edit = changed
    }

    // MARK: - Changing

    /// A change undo can take back: a new timeline, and new decisions about suggestions.
    func commit(_ timeline: EditTimeline, suggestions: [CleanUpSuggestion]? = nil, key: String? = nil) {
        var next = snapshot
        next.timeline = timeline
        if let suggestions { next.suggestions = suggestions }
        commit(next, key: key)
    }

    /// A change undo can take back. Inside a gesture or a sheet (`beginChange`), the step was already taken when it began.
    /// Changes with the same `key` in a quick row (a slider, typing) are one step (`EditHistory.coalescingInterval`).
    func commit(_ next: EditSnapshot, key: String? = nil) {
        let current = snapshot
        // The layers go where their rule says when the cuts change (`CutFollowing`). Inside a gesture, from where the gesture
        // began, so dragging a handle out and back leaves them where they were.
        let next = next.timeline == current.timeline ? next : next.followingCuts(from: changeBase ?? current, current: current)
        guard next != current else { return }
        if changeBase == nil { history.record(current, key: key, at: .now) }
        var changed = edit
        changed.apply(next)
        edit = changed
    }

    /// Changes what undo keeps (texts, media, voice-overs, the cover, the style) as one step; with a `key`, quick changes of
    /// the same kind join one step.
    func change(key: String? = nil, _ update: (inout EditSnapshot) -> Void) {
        var next = snapshot
        update(&next)
        commit(next, key: key)
    }

    /// Changes anything the creator decides on the edit (light, frame, sound, captions shown, what is locked…) as one undo
    /// step; with a `key`, quick changes of the same kind join one step. What listening found isn't the creator's to change
    /// here (`updateFindings`).
    func changeEdit(key: String? = nil, _ update: (inout TakeEdit) -> Void) {
        var changed = edit
        update(&changed)
        assert(Self.findings(of: changed) == Self.findings(of: edit), "What listening found changes with updateFindings")
        commit(EditSnapshot(changed), key: key)
    }

    /// `changeEdit` ending a change that began with a step of its own (`taken`: the language picked before listening in it): while that
    /// is still the last step and nothing changed since, the two are one, and Undo goes back to before both (the language and the lines
    /// heard in it together). Else a step of its own.
    func changeEdit(finishing taken: (before: EditSnapshot, after: EditSnapshot)?, _ update: (inout TakeEdit) -> Void) {
        guard let taken, changeBase == nil, history.lastStep == taken.before, snapshot == taken.after else { return changeEdit(update) }
        var changed = edit
        update(&changed)
        assert(Self.findings(of: changed) == Self.findings(of: edit), "What listening found changes with updateFindings")
        let next = EditSnapshot(changed)
        guard next != taken.after else { return }
        var joined = edit
        joined.apply(next)
        edit = joined
    }

    /// Finishes the last undo step instead of making one (the lines heard for clips that step put in), only while it is still the
    /// last step (`EditHistory.position` as it was then, nothing undone since and nothing going on): Undo then takes back both.
    /// - Returns: false when it isn't, and nothing changed.
    func amendLastStep(at position: Int, _ update: (inout TakeEdit) -> Void) -> Bool {
        guard changeBase == nil, history.position == position, history.canUndo, !history.canRedo else { return false }
        var changed = edit
        update(&changed)
        assert(Self.findings(of: changed) == Self.findings(of: edit), "What listening found changes with updateFindings")
        edit = changed
        return true
    }

    /// Puts what listening found on the edit (transcripts, Clean Up's suggestions, which recordings were heard): never an
    /// undo step, and Undo leaves it (`restore` keeps new suggestions waiting for review). Everything the creator decides
    /// stays as it is.
    func updateFindings(_ update: (inout TakeEdit) -> Void) {
        var changed = edit
        update(&changed)
        var decided = EditSnapshot(changed)
        decided.suggestions = snapshot.suggestions
        assert(decided == snapshot, "A decision of the creator changes with changeEdit, as an undo step")
        edit = changed
    }

    /// Keeps what the editor remembers in the project for the creator, which isn't a change of the video: the look Copy look took and
    /// how Paste look last pasted it (`TakeEdit.copiedLook`, `pasteLookChoice`). Never an undo step, and Undo leaves it; never an
    /// unsaved change either (`hasUnsavedChanges`, owner 08/11/2026): it goes with a draft or the take when they're written for a
    /// real change, and is kept for the take on its own (`RememberedLook`, `EditorPreferencesStoring`).
    func remember(_ update: (inout TakeEdit) -> Void) {
        var changed = edit
        update(&changed)
        assert(EditSnapshot(changed) == snapshot, "A decision of the creator changes with changeEdit, as an undo step")
        assert(Self.findings(of: changed) == Self.findings(of: edit), "What listening found changes with updateFindings")
        guard changed != edit else { return }
        edit = changed
    }

    /// What listening found: the part of the edit no undo step keeps.
    private static func findings(of edit: TakeEdit) -> [AnyHashable] {
        [
            edit.cleanUpAnalyzed, edit.cleanUpAnalyzedSources, edit.cleanUpHearing, edit.pauseHearings, edit.captionTranscript,
            edit.sourceTranscripts, edit.setAsideTranscripts,
        ]
    }

    /// A gesture, a panel's control or a sheet starts changing something, maybe many times: all of it is one undo step,
    /// taken when it ends (`endChange`). Two at once (a slider held while a handle is dragged) are one step, taken when both
    /// have ended.
    func beginChange(by owner: EditChangeOwner = .gesture) {
        changeOwners.insert(owner)
        guard changeBase == nil else { return }
        changeBase = snapshot
    }

    /// The undo steps as a draft keeps them: a gesture or sheet still going (the app left in the middle of a drag) is a step of
    /// its own, back to where it began, so the edit saved with it and its steps agree.
    var draftHistory: EditHistory<EditSnapshot> {
        var steps = history
        if let base = changeBase, base != snapshot { steps.record(base) }
        return steps
    }

    /// `owner`'s change is over (a panel's also when the panel goes away, its control may never say it let go): with no one
    /// else changing, one undo step back to where it began, when anything changed. Never ends another's change.
    func endChange(by owner: EditChangeOwner = .gesture) {
        changeOwners.remove(owner)
        guard changeOwners.isEmpty else { return }
        endAllChanges()
    }

    /// The change still going is called off (a sheet trying something on, Cancel): the edit goes back to where it began, with no
    /// undo step.
    func cancelChanges() {
        changeOwners = []
        guard let base = changeBase else { return }
        changeBase = nil
        restore(base)
    }

    /// The change still going starts again from where it began, still one step (a sheet trying something else on).
    func restartChange() {
        guard let base = changeBase else { return }
        restore(base)
    }

    /// Whatever is still changing is over (Undo, Done, another panel opening): one undo step back to where it began.
    func endAllChanges() {
        changeOwners = []
        guard let base = changeBase else { return }
        changeBase = nil
        if base != snapshot { history.record(base) }
    }

    // MARK: - Undo

    /// Goes back a step (ending a gesture or sheet first); false when there was none.
    @discardableResult
    func undo() -> Bool {
        endAllChanges()
        guard let previous = history.undo(from: snapshot) else { return false }
        restore(previous)
        return true
    }

    /// Goes forward to the step undone last; false when there was none.
    @discardableResult
    func redo() -> Bool {
        endAllChanges()
        guard let next = history.redo(from: snapshot) else { return false }
        restore(next)
        return true
    }

    /// Goes back (or forward) to a step. Suggestions found since keep their place and take the step's decision (what a
    /// removal took out, `removedSpan`, and the try kept of a line, `Attempt.kept`), or wait for review when the step didn't
    /// know them yet.
    private func restore(_ step: EditSnapshot) {
        let decisions = Dictionary(step.suggestions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = edit
        changed.apply(step)
        changed.suggestions = edit.suggestions.map { suggestion in
            var restored = suggestion
            restored.status = decisions[suggestion.id]?.status ?? .pending
            restored.removedSpan = decisions[suggestion.id]?.removedSpan
            restored.cutWhenOpened = decisions[suggestion.id]?.cutWhenOpened
            restored.attempt?.kept = decisions[suggestion.id]?.attempt?.kept
            return restored
        }
        edit = changed
    }
}
