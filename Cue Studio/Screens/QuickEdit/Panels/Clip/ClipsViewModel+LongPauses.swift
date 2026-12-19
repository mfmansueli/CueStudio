//
//  ClipsViewModel+LongPauses.swift
//  Cue Studio
//

import Foundation

/// "Cut long pauses" (Before you edit): Clean up's own pauses, the ones it marks by itself (heard clearly, longer than "Pauses longer
/// than", a natural breath left), cut in every recording the edit plays as one undo step. The silence the video opens on is one of
/// them: it goes as the start row trims it (`CleanUpStart`, a moment before the first sound), in the same step, unless something the
/// creator put on the start keeps it. Words, repeats and anything else stay; a room too noisy to tell pauses apart is said, and
/// nothing is cut.
extension ClipsViewModel {
    func cutLongPauses() async {
        guard isReady else { return }
        let working = toast.showWorking(PartsWords.cuttingPauses)
        await analyzeIfNeeded()
        guard !isClosed, !Task.isCancelled else { return }
        guard analysis == .done else {
            toast.show(PartsWords.couldNotCleanUp, kind: .problem, ending: working)
            return
        }
        if cleanUpPauseHearing == .tooMuchBackgroundSound {
            toast.show(PartsWords.pausesUnreliable, kind: .problem, ending: working)
            return
        }
        let removals = together(pauseCandidates.filter { $0.isMarkedByDefault && cleanUpMarks[$0.id] != false }.compactMap(removal))
        let opening = openingSilenceCut
        guard !removals.isEmpty || opening != nil else {
            toast.show(PartsWords.noLongPauses, ending: working)
            return
        }
        var timeline = edit.timeline
        var cuts: [UUID: TimeSpan] = [:]
        if !removals.isEmpty {
            guard timeline.remove(removals) else {
                toast.show(PartsWords.couldNotCleanUp, kind: .problem, ending: working)
                return
            }
            cuts = Dictionary(removals.map { ($0.id, $0.span) }, uniquingKeysWith: { first, _ in first })
        }
        // The video's start, after the pauses (none of them is in the silence it opens on): what the start row's Trim does, so Put
        // back brings the start back as it brings a pause.
        if let opening, let trimmed = CleanUpStart.trimmed(timeline, to: opening.proposal) {
            timeline = trimmed
            cuts[opening.pauseID] = TimeSpan(start: opening.proposal.from, end: opening.proposal.to)
        }
        guard !cuts.isEmpty else {
            toast.show(PartsWords.noLongPauses, ending: working)
            return
        }
        let decided = edit.suggestions.map { suggestion in
            guard let cut = cuts[suggestion.id] else { return suggestion }
            var removed = suggestion
            removed.status = .removed
            removed.removedSpan = cut
            removed.cutWhenOpened = true
            return removed
        }
        commit(timeline, suggestions: decided)
        toast.show(PartsWords.pausesCut(cuts.count), kind: .cue, action: undoAction, ending: working)
    }

    /// The silence the video opens on, as Cut long pauses takes it: the start row's trim, when its pause is one Cut long pauses
    /// cuts (heard clearly, longer than "Pauses longer than") and no text, photo or video starts in it. Nil otherwise.
    private var openingSilenceCut: (pauseID: UUID, proposal: CleanUpStart.Proposal)? {
        guard let proposal = cleanUpStart, !proposal.keepsIntro, let id = openingPauseID,
              let pause = cleanUpSuggestions.first(where: { $0.id == id }),
              pause.status != .removed, pause.isMarkedByDefault, cleanUpMarks[id] != false else { return nil }
        return (id, proposal)
    }
}
