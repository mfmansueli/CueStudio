//
//  PartPieceTimes.swift
//  Cue Studio
//

import Foundation

/// Where a piece of a take plays in its recording (`TakeParts.Part.words`: a take that jumped over a stretch plays in pieces, the
/// stretch recorded later playing between them). The words heard in the take are lined up with the script's (`WordAlignment`); the
/// piece runs from its first word heard to its last, cut in the pauses next to them, so the stretch it skipped never plays twice.
nonisolated enum PartPieceTimes {
    /// How far into a pause a piece reaches before its first word and after its last (half the pause when it is shorter).
    static let breath: TimeInterval = 0.3

    /// The seconds of the recording that say `words` (indices of `script`, `ScriptWords.tokens`), from `heard`, the words heard in
    /// it; nil when too few of them are heard to say.
    static func span(
        of words: Range<Int>, script: [String], heard: [CaptionWord], language: CueLanguage?, duration: TimeInterval
    ) -> TimeSpan? {
        guard !words.isEmpty, !heard.isEmpty else { return nil }
        // Each heard word's keys, as the script's are made, and the heard word each one comes from.
        var keys: [String] = []
        var owners: [Int] = []
        for (index, word) in heard.enumerated() {
            for key in ScriptWords.tokens(in: word.text, language: language) {
                keys.append(key)
                owners.append(index)
            }
        }
        let matches = WordAlignment.reliable(WordAlignment.matches(keys, script), keys: keys)
        let inside = matches.filter { words.contains($0.second) }.map { owners[$0.first] }
        guard let first = inside.min(), let last = inside.max(), inside.count >= min(2, words.count) else { return nil }
        let before = first > 0 ? heard[first - 1].end : nil
        let after = last < heard.count - 1 ? heard[last + 1].start : nil
        let start = max(0, heard[first].start - min(breath, before.map { (heard[first].start - $0) / 2 } ?? breath))
        let end = min(duration, heard[last].end + min(breath, after.map { ($0 - heard[last].end) / 2 } ?? breath))
        return end > start ? TimeSpan(start: start, end: end) : nil
    }

    /// Without the words: the take's length shared among its pieces (`pieces`, in order) by how many words each says, as the review
    /// counts a part's length (`TakeParts.seconds`).
    static func shared(_ words: Range<Int>, among pieces: [Range<Int>], duration: TimeInterval) -> TimeSpan {
        let ordered = pieces.sorted { $0.lowerBound < $1.lowerBound }
        let total = Double(max(1, ordered.reduce(0) { $0 + $1.count }))
        let before = Double(ordered.prefix { $0.lowerBound < words.lowerBound }.reduce(0) { $0 + $1.count })
        return TimeSpan(start: duration * before / total, end: duration * min(total, before + Double(words.count)) / total)
    }
}
