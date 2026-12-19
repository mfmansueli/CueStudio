//
//  CleanUpSuggestion+Cut.swift
//  Cue Studio
//

import Foundation

/// What removing a suggestion takes out of its recording: the one rule the list, the timeline's yellow marks, the time saved,
/// Listen and the cut itself all read, so what is shown is what is heard and what is cut.
///
/// A pause is a silence (its `span` widened by `SilenceDetector.padding` on each side, as the detector found it); removing it
/// leaves `PauseGap.seconds` of that silence, half on each side, so the words never lose their first or last sound. A silence heard
/// from a recording's first reading, or to its last, has no word on that side: its cut runs to that edge. A pause
/// shorter than the gap plus `minimumCut` isn't touched: a gap is never made longer than the pause was. A word, a filler or a
/// retake goes as it was heard. A pause heard against a background or under a soft voice (`hearing`, D16) keeps its wider
/// margins: its edges could be the end of a word, so a gap only ever widens them (Relaxed), never narrows them (Tight).
nonisolated extension CleanUpSuggestion {
    /// Less than this would be cut: the pause isn't offered (nothing worth hearing changes).
    static let minimumCut: TimeInterval = 0.1
    /// A silence heard this close to an edge of its recording reaches it: half a loudness reading (`TakeEditService` reads one every
    /// 0.05 s, so a silence heard from the first reading starts at 0 and one after a loud first reading at 0.05).
    static let edgeReach: TimeInterval = 0.025

    /// The silence a pause stands for, in seconds of its recording: the one it was heard as (`silence`), or its span and the
    /// breath on each side.
    var heardSilence: TimeSpan {
        silence ?? TimeSpan(start: max(0, span.start - SilenceDetector.padding), end: span.end + SilenceDetector.padding)
    }

    /// What removing it now, with `gap`, takes out of its recording (at most `recordingLength` long); nil for a pause too short
    /// to leave that gap. A removed one gives what it took out (`removedSpan`).
    func cut(leaving gap: PauseGap, recordingLength: TimeInterval? = nil) -> TimeSpan? {
        if status == .removed, let removedSpan { return removedSpan }
        guard kind == .pause else { return span }
        // The detector's span already leaves the padding on each side (Natural, as every cut did before the choice): another
        // gap moves both ends by the difference.
        // The breath follows the script's punctuation before the pause, and the cut stays between the words (`PauseJoin`).
        let wanted = SilenceDetector.padding - PauseJoin.breath(gap, after: stop) / 2
        let change = hearing == nil ? wanted : min(0, wanted)
        let between = PauseJoin.narrowed(TimeSpan(start: max(0, span.start - change), end: span.end + change), between: wordBounds)
        var start = between.start
        var end = between.end
        // A sliver left at either end of the recording would go with the cut anyway (`EditTimeline.minimumDuration`): no word
        // is there to keep a gap for, so the cut says so and what it shows is what goes. A silence heard from the recording's
        // first reading, or to its last, has no word on that side either, but the breath left there (the detector's padding,
        // 0.12 s) outlasts that minimum: it played alone, a few frames of the take's start or end at a join (19/12/2026, a video
        // in parts on the 15 Pro: two 0.12 s pieces, three cuts in 8 frames). The cut runs to that edge. A sound heard nearer the
        // edge keeps its breath, and a word heard there is never cut, however short (`CutPieces` gives it its time). A recording
        // silent from edge to edge has no pause: it's there for what it shows, and cutting it would take the whole clip.
        let silentFromStart = heardSilence.start < Self.edgeReach
        let silentToEnd = recordingLength.map { $0 - heardSilence.end < Self.edgeReach } ?? false
        if silentFromStart, silentToEnd { return nil }
        if !hasWordBefore, start < EditTimeline.minimumDuration || silentFromStart { start = 0 }
        if let recordingLength, !hasWordAfter(in: recordingLength),
           recordingLength - end < EditTimeline.minimumDuration || silentToEnd { end = recordingLength }
        let cut = TimeSpan(start: start, end: end)
        guard cut.duration >= Self.minimumCut else { return nil }
        return cut
    }

    /// The words the cut stays between. A recording's first word is often timed too early and its last one too late: they hold the
    /// video's start and end (`CleanUpStart`, `CleanUpEnd`), not the cut at a part's edge, which follows the silence as heard.
    private var wordBounds: TimeSpan? {
        guard let wordsAround else { return nil }
        return TimeSpan(
            start: wordsAround.end >= Self.noWordAfter ? min(wordsAround.start, heardSilence.start) : wordsAround.start,
            end: wordsAround.start <= 0 ? max(wordsAround.end, heardSilence.end) : wordsAround.end
        )
    }

    /// A word heard between the recording's start and the pause, even where the sound was too low to tell.
    private var hasWordBefore: Bool { (wordsAround?.start ?? 0) >= Self.edgeReach }

    /// A word heard between the pause and the recording's end.
    private func hasWordAfter(in recordingLength: TimeInterval) -> Bool {
        recordingLength - (wordBounds?.end ?? recordingLength) >= Self.edgeReach
    }

    /// The suggestion with its span set to what removing it with `gap` takes out (the timeline cuts suggestions by their span);
    /// nil when there's nothing to take out.
    func removal(leaving gap: PauseGap, recordingLength: TimeInterval? = nil) -> CleanUpSuggestion? {
        guard let cut = cut(leaving: gap, recordingLength: recordingLength) else { return nil }
        var removal = self
        removal.span = cut
        return removal
    }
}
