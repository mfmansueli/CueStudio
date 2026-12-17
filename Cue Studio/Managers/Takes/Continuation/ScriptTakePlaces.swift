//
//  ScriptTakePlaces.swift
//  Cue Studio
//

import Foundation

/// Where takes sit in a script as it is now: the texts they read, each cut into words once, and their places found again in it
/// (`ScriptPlaceFinder`).
nonisolated struct ScriptTakePlaces: Sendable {
    /// What a take covers, in words of the script now.
    struct Placed: Equatable, Sendable {
        let take: Take
        let start: Int
        /// The word the next take goes on from: a sentence's start.
        let end: Int
        /// The word it really got to, past `end` when it stopped inside a sentence.
        let stopped: Int
        /// Most of what it read was rewritten since: it keeps its place, but says other words than the script now.
        let isRewritten: Bool
        /// Stretches inside it that a drag forward jumped over (`TakeReading.skipped`), from a sentence's start to where it read on.
        var skipped: [Range<Int>] = []
        /// Words written into its passage since it was recorded (more than a few in a row): no take says them.
        var added: [Range<Int>] = []

        /// What it plays: the whole of it, or the pieces between the stretches no one said (those written in since only when asked: a
        /// video of whole takes isn't taken apart by an edit of its script).
        func pieces(withAdded: Bool) -> [Range<Int>] {
            var pieces: [Range<Int>] = []
            var from = start
            let gaps = skipped + (withAdded ? added : [])
            for gap in gaps.sorted(by: { $0.lowerBound < $1.lowerBound }) where gap.lowerBound > from && gap.upperBound < end {
                pieces.append(from..<gap.lowerBound)
                from = gap.upperBound
            }
            return pieces + [from..<end]
        }
    }

    let script: Script
    let now: ScriptSentences
    private var read: [String: (sentences: ScriptSentences, finder: ScriptPlaceFinder)] = [:]

    init(script: Script) {
        self.script = script
        now = ScriptSentences(text: script.text, language: script.language)
    }

    /// Nil when it covers nothing, or where it started or stopped is gone from the script.
    mutating func place(_ take: Take) -> Placed? {
        guard let start = start(of: take), let end = end(of: take), end.next > start, let read = readWords(of: take) else { return nil }
        let added = read.kept < 0.5 ? [] : text(of: take)?.finder.added(
            in: start..<end.next, read: read.words, longerThan: ScriptSentences.imprecision
        ) ?? []
        return Placed(
            take: take, start: start, end: end.next, stopped: end.stopped, isRewritten: read.kept < 0.5, skipped: skipped(by: take), added: added
        )
    }

    /// The stretches `take` jumped over, in words now: from the sentence it had got to (as a stop there would go on) to the sentence it
    /// read on from. One a word or two long is no gap.
    private mutating func skipped(by take: Take) -> [Range<Int>] {
        guard let reading = take.reading, let skips = reading.skipped, let (sentences, finder) = text(of: take) else { return [] }
        return skips.compactMap { skip in
            let from = sentences.next(afterStoppingAt: sentences.words.word(at: skip.from), heard: reading.followedVoice)
            let to = sentences.start(near: sentences.words.word(at: skip.to))
            guard let start = finder.end(before: from), let end = finder.start(at: to), end - start > ScriptSentences.imprecision else { return nil }
            return start..<end
        }
    }

    /// The words `take` read, in the text it read, and how much of them is still in the script.
    private mutating func readWords(of take: Take) -> (words: Range<Int>, kept: Double)? {
        guard let reading = take.reading, let (sentences, finder) = text(of: take) else { return nil }
        let start = sentences.start(near: sentences.words.word(at: reading.start))
        let end = max(start, sentences.words.word(at: reading.end))
        return (start..<end, finder.kept(start..<end))
    }

    /// The word `take` started at.
    mutating func start(of take: Take) -> Int? {
        guard let reading = take.reading, let (sentences, finder) = text(of: take) else { return nil }
        return finder.start(at: sentences.start(near: sentences.words.word(at: reading.start)))
    }

    /// The word the next take goes on from after `take`, and the one it stopped at. Known even when where it started is gone.
    mutating func end(of take: Take) -> (next: Int, stopped: Int)? {
        guard let reading = take.reading, let (sentences, finder) = text(of: take) else { return nil }
        let stopped = sentences.words.word(at: reading.end)
        // A text that never moved stopped where it started, whatever its sentence.
        let next = reading.end == reading.start
            ? sentences.start(near: stopped) : sentences.next(afterStoppingAt: stopped, heard: reading.followedVoice)
        return finder.end(before: next).map { ($0, $0 + max(0, stopped - next)) }
    }

    /// A take from before takes noted what they read, about as long as the script reads (two thirds, for a fast reader): the whole script.
    func isOldWholeTake(_ take: Take) -> Bool {
        guard take.reading == nil, let text = take.captionScript(current: script)?.text, !text.isEmpty else { return false }
        let recorded = take.edit?.sourceDuration ?? take.duration
        return recorded >= ReadTime.seconds(for: text, language: script.language) * 2 / 3
    }

    private mutating func text(of take: Take) -> (sentences: ScriptSentences, finder: ScriptPlaceFinder)? {
        guard let text = take.captionScript(current: script)?.text else { return nil }
        if let known = read[text] { return known }
        let sentences = text == script.text ? now : ScriptSentences(text: text, language: script.language)
        let entry = (sentences, ScriptPlaceFinder(read: sentences.words, now: now.words))
        read[text] = entry
        return entry
    }
}
