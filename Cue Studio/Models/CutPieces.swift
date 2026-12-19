//
//  CutPieces.swift
//  Cue Studio
//

import Foundation

/// What an automatic cut (Clean up's Remove, Auto edit, Before you edit's Cut long pauses) leaves between two cuts, or between a cut
/// and a clip's edge: never a piece shorter than `minimumPiece`, which plays as a flicker of a few frames (19/12/2026, a video in
/// parts on the 15 Pro: two 0.12 s pieces at a join, three cuts in 8 frames). A short piece with no word in it (heard as silence, or
/// between words by what Clean up heard around its cuts, `CleanUpSuggestion.wordsAround`: the breath between two "um"s) goes with the
/// cut beside it; one that holds a word, or a sound nobody can tell from one, stays and grows to `minimumPiece` into the pauses cut
/// beside it (their breath comes back), never into an "um" or a repeat being cut. A pause cut left shorter than
/// `CleanUpSuggestion.minimumCut` that way isn't cut. Pieces at least that long stay as they were. Pure, so it is tested with made-up
/// cuts.
nonisolated enum CutPieces {
    /// Less than this between two cuts, or between a cut and a clip's edge, plays as a flicker.
    static let minimumPiece: TimeInterval = 0.3

    /// `removals` (their `span`: what goes, in seconds of their recording) as they go together: a short piece with no word added to
    /// the cut beside it, and the pause cuts beside a short piece with one narrowed to give it `minimumPiece`.
    /// - Parameters:
    ///   - silences: what each recording (nil: the take) was heard silent in (its pauses' `heardSilence`).
    ///   - words: the words heard in each recording, when they were: a piece with one is never taken for silence.
    static func tidied(
        _ removals: [CleanUpSuggestion], in timeline: EditTimeline, silences: [UUID?: [TimeSpan]], words: [UUID?: [TimeSpan]] = [:]
    ) -> [CleanUpSuggestion] {
        var cuts = removals
        for segment in timeline.segments {
            let source = segment.sourceID
            let mine = cuts.indices.filter { cuts[$0].sourceID == source && cuts[$0].span.overlaps(segment.span) }
            guard !mine.isEmpty else { continue }
            let pieces = segment.span.subtracting(mine.map { cuts[$0].span })
            for piece in pieces where piece.duration < minimumPiece - tolerance {
                let before = mine.first { abs(cuts[$0].span.end - piece.start) < tolerance }
                let after = mine.first { abs(cuts[$0].span.start - piece.end) < tolerance }
                guard before != nil || after != nil else { continue }
                let beside = (before: before.map { cuts[$0] }, after: after.map { cuts[$0] })
                if holdsNoWord(piece, beside: beside, silences: silences[source] ?? [], words: words[source] ?? []) {
                    if let before {
                        cuts[before].span.end = piece.end
                    } else if let after {
                        cuts[after].span.start = piece.start
                    }
                } else {
                    grow(piece, before: before, after: after, in: &cuts)
                }
            }
        }
        return cuts.filter { $0.kind != .pause || $0.span.duration >= CleanUpSuggestion.minimumCut - tolerance }
    }

    // MARK: - Private

    /// Two seconds of a recording this close are the same edge (a cut's rounding).
    private static let tolerance: TimeInterval = 0.000_1

    /// No word heard in it, and either silent all through or, by each cut beside it that knows its words, with no word before the
    /// next cut. Both cuts must agree: word times are approximate, so one alone could place a word outside the piece it was said in.
    private static func holdsNoWord(
        _ piece: TimeSpan, beside: (before: CleanUpSuggestion?, after: CleanUpSuggestion?), silences: [TimeSpan], words: [TimeSpan]
    ) -> Bool {
        guard !words.contains(where: { $0.overlaps(piece) }) else { return false }
        if piece.subtracting(silences).allSatisfy({ $0.duration <= 0.001 }) { return true }
        let next = beside.before?.wordsAround.map { $0.start <= piece.start + 0.001 && $0.end >= piece.end - 0.001 }
        let previous = beside.after?.wordsAround.map { $0.start <= piece.start + 0.001 }
        let known = [next, previous].compactMap(\.self)
        return !known.isEmpty && known.allSatisfy(\.self)
    }

    /// Narrows the pause cuts beside `piece` so it lasts `minimumPiece`: half of what it lacks from each, more from one when the
    /// other can't give it. A word cut (a filler, a repeat) stays whole, and a piece beside word cuts alone stays as it is.
    private static func grow(_ piece: TimeSpan, before: Int?, after: Int?, in cuts: inout [CleanUpSuggestion]) {
        let missing = minimumPiece - piece.duration
        let left = before.map { cuts[$0].kind == .pause ? cuts[$0].span.duration : 0 } ?? 0
        let right = after.map { cuts[$0].kind == .pause ? cuts[$0].span.duration : 0 } ?? 0
        let fromRight = min(right, max(missing / 2, missing - left))
        let fromLeft = min(left, missing - fromRight)
        if let before, fromLeft > 0 { cuts[before].span.end -= fromLeft }
        if let after, fromRight > 0 { cuts[after].span.start += fromRight }
    }
}
