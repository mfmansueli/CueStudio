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
        let inside = aligned(heard, to: script, language: language).filter { words.contains($0.script) }.map(\.heard)
        guard let first = inside.min(), let last = inside.max(), inside.count >= min(2, words.count) else { return nil }
        let before = first > 0 ? heard[first - 1].end : nil
        let after = last < heard.count - 1 ? heard[last + 1].start : nil
        let start = max(0, heard[first].start - min(breath, before.map { (heard[first].start - $0) / 2 } ?? breath))
        let end = min(duration, heard[last].end + min(breath, after.map { ($0 - heard[last].end) / 2 } ?? breath))
        return end > start ? TimeSpan(start: start, end: end) : nil
    }

    /// Where a part that stopped inside a sentence the next part says again stops instead (`JoinRepeat`): the end of `kept`'s span, only
    /// when the recording is heard saying both its last words (within `ScriptSentences.imprecision`) and, after them, the sentence's
    /// first words again. A recording heard only up to an earlier word (the recognizer missed the rest, or the take's place says more
    /// than it read) isn't cut: a guess there would take words said once.
    static func repeatEnd(
        keeping kept: Range<Int>, script: [String], heard: [CaptionWord], language: CueLanguage?, duration: TimeInterval
    ) -> TimeInterval? {
        guard !kept.isEmpty else { return nil }
        let slack = ScriptSentences.imprecision
        let matched = aligned(heard, to: script, language: language)
        guard let last = matched.filter({ kept.contains($0.script) }).map(\.heard).max(),
              matched.contains(where: { kept.contains($0.script) && $0.script >= kept.upperBound - 1 - slack }),
              matched.contains(where: { $0.heard > last && $0.script >= kept.upperBound && $0.script <= kept.upperBound + slack })
        else { return nil }
        return span(of: kept, script: script, heard: heard, language: language, duration: duration)?.end
    }

    /// The heard words lined up with the script's (`WordAlignment`, only the reliable matches): each heard word's index and the
    /// script word it says.
    private static func aligned(_ heard: [CaptionWord], to script: [String], language: CueLanguage?) -> [(heard: Int, script: Int)] {
        // Each heard word's keys, as the script's are made, and the heard word each one comes from.
        var keys: [String] = []
        var owners: [Int] = []
        for (index, word) in heard.enumerated() {
            for key in ScriptWords.tokens(in: word.text, language: language) {
                keys.append(key)
                owners.append(index)
            }
        }
        return WordAlignment.reliable(WordAlignment.matches(keys, script), keys: keys).map { (owners[$0.first], $0.second) }
    }

    /// The stretches `take` jumped over (`TakeReading.skipped`, a drag forward), in words of the text it read, as `ScriptTakePlaces` places
    /// them (from the sentence after it stopped to the one it read on from), with the raw places too: they take no share of its length
    /// (`shared`). The editor cuts a take in pieces by them, and Before you edit's preview shows a piece by them.
    static func skipped(by take: Take) -> [Range<Int>] {
        guard let read = take.scriptReference, let reading = take.reading, let skips = reading.skipped else { return [] }
        let sentences = ScriptSentences(text: read.text, language: read.language)
        return skips.map { skip in
            let from = sentences.words.word(at: skip.from), to = sentences.words.word(at: skip.to)
            let lower = min(from, sentences.next(afterStoppingAt: from, heard: reading.followedVoice))
            return lower..<max(lower + 1, to, sentences.start(near: to))
        }
    }

    /// Without the words: the take's length shared among its pieces (`pieces`) by how many words each says, as the review counts a
    /// part's length (`TakeParts.seconds`). A stretch between two pieces that the take read (a middle a later take redid, decision F)
    /// takes its share too; one it jumped over (`skipped`, a drag forward, `TakeReading.skipped`) doesn't.
    static func shared(_ words: Range<Int>, among pieces: [Range<Int>], skipped: [Range<Int>] = [], duration: TimeInterval) -> TimeSpan {
        let ordered = pieces.sorted { $0.lowerBound < $1.lowerBound }
        let redone = zip(ordered, ordered.dropFirst()).compactMap { earlier, later -> Range<Int>? in
            let between = earlier.upperBound..<max(earlier.upperBound, later.lowerBound)
            return between.isEmpty || skipped.contains { $0.overlaps(between) } ? nil : between
        }
        let read = (ordered + redone).sorted { $0.lowerBound < $1.lowerBound }
        let total = Double(max(1, read.reduce(0) { $0 + $1.count }))
        let before = Double(read.prefix { $0.lowerBound < words.lowerBound }.reduce(0) { $0 + $1.count })
        return TimeSpan(start: duration * before / total, end: duration * min(total, before + Double(words.count)) / total)
    }
}
