//
//  QuickEditViewModel+JoinRepeats.swift
//  Cue Studio
//

import Foundation

/// Parts put together (`assembleParts`, `bringNewParts`): a part that stopped inside a sentence the next part says again from its start
/// is cut where that sentence begins in it (`JoinRepeat`), at the words heard in its recording, so the sentence plays once. A part that
/// can't be heard saying its last words and then the sentence's start again isn't cut (`PartPieceTimes.repeatEnd`: a guess could take
/// words said once), and a clip the creator already cut shorter stays as it is.
extension QuickEditViewModel {
    /// Less than this past the cut is a breath, not words said twice.
    static let shortestRepeat: TimeInterval = 0.2

    /// For each of `takes` (in the order they play) that the next one says again from inside its last sentence: the second of its
    /// recording it stops at instead. `pieces`: indices that play in pieces, already cut at their words.
    func repeatEnds(of takes: [Take], skipping pieces: Set<Int> = []) async -> [Int: TimeInterval] {
        var ends: [Int: TimeInterval] = [:]
        for index in takes.indices.dropLast() where !pieces.contains(index) && !isClosed {
            let take = takes[index]
            guard let kept = JoinRepeat.kept(by: take, before: takes[index + 1], script: library.script(id: take.scriptID)) else { continue }
            let heard = await heardWords(of: take)
            ends[index] = PartPieceTimes.repeatEnd(
                keeping: kept, script: heard.tokens, heard: heard.words, language: take.scriptReference?.language, duration: take.duration
            )
        }
        return ends
    }

    /// Cuts each recording (`sources`, by the same index as `ends`; nil: the take) at its end, as one undo step. How many were cut.
    func cutRepeats(_ ends: [Int: TimeInterval], sources: [Int: UUID?]) -> Int {
        var cut = edit
        var count = 0
        for (index, end) in ends {
            guard let source = sources[index], Self.cutRepeat(of: source, at: end, in: &cut) else { continue }
            count += 1
        }
        if count > 0 { document.changeEdit { $0 = cut } }
        return count
    }

    /// Cuts the last clip of `source` (nil: the take) at `end` of its recording, when it plays on past it.
    static func cutRepeat(of source: UUID?, at end: TimeInterval, in edit: inout TakeEdit) -> Bool {
        let clips = edit.timeline.segments.filter { $0.sourceID == source }
        guard let last = clips.max(by: { $0.sourceEnd < $1.sourceEnd }), last.sourceStart < end, last.sourceEnd > end + shortestRepeat else {
            return false
        }
        return edit.timeline.trimSegment(id: last.id, edge: .end, toSource: end)
    }
}
