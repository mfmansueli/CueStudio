//
//  ClipsViewModel+LongPauses.swift
//  Cue Studio
//

import Foundation

/// "Cut long pauses" (Before you edit): Clean up's own pauses, the ones it marks by itself (heard clearly, longer than "Pauses longer
/// than", a natural breath left), cut in every recording the edit plays as one undo step. Words, repeats and anything else stay; a room
/// too noisy to tell pauses apart is said, and nothing is cut.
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
        let removals = pauseCandidates.filter { $0.isMarkedByDefault && cleanUpMarks[$0.id] != false }.compactMap(removal)
        guard !removals.isEmpty else {
            toast.show(PartsWords.noLongPauses, ending: working)
            return
        }
        var timeline = edit.timeline
        guard timeline.remove(removals) else {
            toast.show(PartsWords.couldNotCleanUp, kind: .problem, ending: working)
            return
        }
        let cuts = Dictionary(removals.map { ($0.id, $0.span) }, uniquingKeysWith: { first, _ in first })
        let decided = edit.suggestions.map { suggestion in
            guard let cut = cuts[suggestion.id] else { return suggestion }
            var removed = suggestion
            removed.status = .removed
            removed.removedSpan = cut
            removed.cutWhenOpened = true
            return removed
        }
        commit(timeline, suggestions: decided)
        toast.show(PartsWords.pausesCut(removals.count), kind: .cue, action: undoAction, ending: working)
    }
}
