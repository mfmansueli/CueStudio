//
//  ClipsViewModel+LongPauses.swift
//  Cue Studio
//

import Foundation

/// "Cut long pauses" (Before you edit): Clean up's own pauses, the ones it marks by itself (heard clearly, longer than "Pauses longer
/// than", a natural breath left), cut in every recording the edit plays as one undo step. The silences the video opens and closes on
/// are among them: the start goes as the start row trims it (`CleanUpStart`, a moment before the first sound), the end keeps half a
/// second after the last sound (`CleanUpEnd`), in the same step, unless something the creator put there keeps it. Words, repeats
/// and anything else stay; a room too noisy to tell pauses apart is said, and nothing is cut.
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
        let closing = closingSilence
        let removals = together(pauseCandidates.filter { pause in
            pause.isMarkedByDefault && cleanUpMarks[pause.id] != false && pause.id != closing?.pauseID
        }.compactMap(removal))
        let opening = openingSilenceCut
        let ending = closing?.trim
        guard !removals.isEmpty || opening != nil || ending != nil else {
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
        // And its end, a breath after the last sound (a take that stopped by itself ends on seconds of quiet).
        if let ending, let trimmed = CleanUpEnd.trimmed(timeline, to: ending) {
            timeline = trimmed
            cuts[ending.pauseID] = TimeSpan(start: ending.to, end: ending.from)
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

    /// The silence the video closes on (a take's, running to where the edit ends), and its trim (`CleanUpEnd`) when Cut long pauses
    /// takes it: heard clearly, longer than "Pauses longer than", with no text, photo or video ending in it. That pause is never cut as
    /// a pause: the end keeps `CleanUpEnd.margin` after the last sound, or stays.
    private var closingSilence: (pauseID: UUID, trim: CleanUpEnd.Proposal?)? {
        let timeline = edit.timeline
        let pauses = edit.suggestions.filter { $0.status != .removed }
        let sources = edit.sources
        let isTake: (UUID?) -> Bool = { source in source == nil || sources.first { $0.id == source }?.takeID != nil }
        guard let pause = CleanUpEnd.closingPause(timeline: timeline, pauses: pauses, isTake: isTake) else { return nil }
        guard let heard = cleanUpSuggestions.first(where: { $0.id == pause.id }), heard.isMarkedByDefault, cleanUpMarks[pause.id] != false else {
            return (pause.id, nil)
        }
        let source = timeline.segments.last?.sourceID
        let transcript = source == nil ? edit.captionTranscript : edit.sourceTranscripts.first { $0.sourceID == source }
        let visual = edit.editedTexts(in: timeline).map { $0.span.end } + edit.media.compactMap { $0.editedSpan(in: timeline)?.end }
        let trim = CleanUpEnd.proposal(timeline: timeline, pauses: pauses, words: transcript?.words ?? [], visualEnds: visual, isTake: isTake)
        return (pause.id, trim?.keepsOutro == false ? trim : nil)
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
