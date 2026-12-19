//
//  PauseJoin.swift
//  Cue Studio
//

import Foundation

/// Where a pause is cut, so the join sounds like a breath and not like a cut (owner, 17/12/2026). The same rule for Clean up's pauses and
/// Before you edit's Cut long pauses (`CleanUpSuggestion.cut(leaving:)`).
/// - **Between words:** the words Clean up heard on each side of the pause (measured, never estimated) bound the cut, which never takes
///   a word's first or last sound. Words only narrow a cut, never widen it.
/// - **The breath follows the script:** "Gap left" is scaled by what the script has before the pause: longer after a sentence ends,
///   as chosen after a comma, shorter inside a phrase. Tight stays shorter than Natural, and Natural than Relaxed, for every mark.
/// Without words or a script that the take follows, a pause is cut as it always was. Pure.
nonisolated enum PauseJoin {
    /// What the script has right before a pause.
    enum Stop: String, Codable, Sendable {
        /// A sentence ends: ".", "?", "!", "…", "。".
        case sentence
        /// A comma, a colon, a semicolon or a dash.
        case clause
        /// Inside a phrase: a hesitation.
        case none

        /// How much of "Gap left" stays.
        var share: Double {
            switch self {
            case .sentence: 1.5
            case .clause: 1
            case .none: 0.75
            }
        }
    }

    /// The silence a pause cut with `gap` leaves, after `stop` (nil: as chosen).
    static func breath(_ gap: PauseGap, after stop: Stop?) -> TimeInterval {
        gap.seconds * (stop?.share ?? 1)
    }

    /// What a word ends with, as the script writes it.
    static func stop(after word: String) -> Stop {
        guard let last = word.trimmingCharacters(in: .whitespaces).unicodeScalars.reversed().first(where: { !closing.contains($0) }) else { return .none }
        if sentenceEnds.contains(last) { return .sentence }
        if clauseEnds.contains(last) { return .clause }
        return .none
    }

    /// The pauses of `suggestions` with the words around them (`CleanUpSuggestion.wordsAround`) and what the script has before them
    /// (`stop`, only when `followsScript`: the words carry the script's punctuation). Other suggestions are left as they are.
    static func marked(_ suggestions: [CleanUpSuggestion], words: [CaptionWord], followsScript: Bool) -> [CleanUpSuggestion] {
        let words = words.filter { !$0.text.isEmpty }.sorted { $0.start < $1.start }
        guard !words.isEmpty else { return suggestions }
        return suggestions.map { suggestion in
            guard suggestion.kind == .pause else { return suggestion }
            let middle = (suggestion.span.start + suggestion.span.end) / 2
            guard let after = words.firstIndex(where: { $0.start >= middle }), after > 0 else { return suggestion }
            let before = words[after - 1]
            let next = words[after]
            // A word timed with others says nothing of where it ends; one that runs into the pause was heard wrong.
            guard !before.isEstimated, !next.isEstimated, before.end <= next.start else { return suggestion }
            var marked = suggestion
            marked.wordsAround = TimeSpan(start: before.end, end: next.start)
            if followsScript { marked.stop = stop(after: before.text) }
            return marked
        }
    }

    /// The joins of `timeline` (the index of the clip after each) where a pause was cut out of one recording, the clip before ending
    /// where the cut starts and the one after starting where it ends: the room's own sound is on both sides, kept under the join
    /// with no dip (`EditedComposition.levels`). Joins after words, fillers or retakes keep their dip against a click.
    static func quietJoins(in timeline: EditTimeline, suggestions: [CleanUpSuggestion]) -> Set<Int> {
        let cuts = suggestions.filter { $0.kind == .pause && $0.status == .removed }.map { ($0.sourceID, $0.removedSpan ?? $0.span) }
        guard !cuts.isEmpty else { return [] }
        let segments = timeline.segments
        return Set(segments.indices.dropFirst().filter { index in
            let before = segments[index - 1]
            let after = segments[index]
            guard before.sourceID == after.sourceID else { return false }
            return cuts.contains { source, cut in
                source == before.sourceID && abs(before.sourceEnd - cut.start) < joinTolerance && abs(after.sourceStart - cut.end) < joinTolerance
            }
        })
    }

    /// The pause cut out between `before` and `after` (its index in `suggestions`), nil when their join isn't one.
    static func cutPause(between before: EditSegment, and after: EditSegment, in suggestions: [CleanUpSuggestion]) -> Int? {
        guard before.sourceID == after.sourceID else { return nil }
        return suggestions.firstIndex { suggestion in
            guard suggestion.kind == .pause, suggestion.status == .removed, suggestion.sourceID == before.sourceID else { return false }
            let cut = suggestion.removedSpan ?? suggestion.span
            return abs(before.sourceEnd - cut.start) < joinTolerance && abs(after.sourceStart - cut.end) < joinTolerance
        }
    }

    /// Where the speech around the pause cut out between `before` and `after` stops and starts again (seconds of the recording):
    /// the words measured around it, else the pause as heard. Nil when their join isn't a pause cut.
    static func silence(between before: EditSegment, and after: EditSegment, in suggestions: [CleanUpSuggestion]) -> TimeSpan? {
        cutPause(between: before, and: after, in: suggestions).map { index in
            let pause = suggestions[index]
            guard let words = pause.wordsAround else { return pause.span }
            // With no word on a side (the pause before the first, after the last) a sound may still be there: the silence as heard.
            return TimeSpan(
                start: words.start > 0 ? words.start : pause.heardSilence.start,
                end: words.end < CleanUpSuggestion.noWordAfter ? words.end : pause.heardSilence.end
            )
        }
    }

    /// `cut` kept between the words around it.
    static func narrowed(_ cut: TimeSpan, between words: TimeSpan?) -> TimeSpan {
        guard let words else { return cut }
        return TimeSpan(start: max(cut.start, words.start), end: max(min(cut.end, words.end), max(cut.start, words.start)))
    }

    /// How close a clip's end must be to where a cut started to be that cut's join (a frame is 1/60 s).
    private static let joinTolerance: TimeInterval = 0.002

    private static let sentenceEnds: Set<Unicode.Scalar> = [".", "?", "!", "…", "。", "？", "！", "؟", "।", "։", "።"]
    private static let clauseEnds: Set<Unicode.Scalar> = [",", ";", ":", "—", "–", "、", "，", "；", "：", "،", "؛"]
    /// Quotes and brackets that close after the mark: "said." stays a sentence end.
    private static let closing: Set<Unicode.Scalar> = ["\"", "'", "”", "’", "»", ")", "]", "」", "』", "）"]
}
