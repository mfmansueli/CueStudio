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
        /// For the words where it starts, ends or is cut (`skipped`, `added`), the word of the text it read (`Take.scriptReference`).
        var readWords: [Int: Int] = [:]

        /// `words` of the script now as words of the text it read, to cut its video by the transcript.
        func read(_ words: Range<Int>) -> Range<Int>? {
            guard let lower = readWords[words.lowerBound], let upper = readWords[words.upperBound], upper >= lower else { return nil }
            return lower..<upper
        }

        /// What it plays: the whole of it, or the pieces between the stretches no one said (those written in since only when asked: a
        /// video of whole takes isn't taken apart by an edit of its script).
        func pieces(withAdded: Bool) -> [Range<Int>] {
            var pieces: [Range<Int>] = []
            var from = start
            let gaps = skipped + (withAdded ? added : [])
            for gap in gaps.sorted(by: { $0.lowerBound < $1.lowerBound }) {
                let lower = max(gap.lowerBound, from), upper = min(gap.upperBound, end)
                guard upper > lower else { continue }
                if lower > from { pieces.append(from..<lower) }
                from = upper
            }
            if from < end { pieces.append(from..<end) }
            // All of it unsaid (written over since): it keeps its place, as a rewritten take does.
            return pieces.isEmpty ? [start..<end] : pieces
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
        // Whole sentences: the gap is recorded as a sentence, and a take placed there starts and stops at sentences.
        let added = read.kept < 0.5 ? [] : (text(of: take)?.finder.added(
            in: start..<end.next, read: read.words, longerThan: ScriptSentences.imprecision
        ) ?? []).map { now.sentence(around: $0.lowerBound).lowerBound..<now.sentence(around: $0.upperBound - 1).upperBound }
        var placed = Placed(
            take: take, start: start, end: end.next, stopped: end.stopped, isRewritten: read.kept < 0.5, skipped: skipped(by: take), added: added
        )
        if let finder = text(of: take)?.finder {
            let cuts = [start, end.next] + (placed.skipped + added).flatMap { [$0.lowerBound, $0.upperBound] }
            placed.readWords = Dictionary(cuts.map { ($0, finder.readWord(at: $0)) }) { first, _ in first }
        }
        return placed
    }

    /// `words` of the script now as words of the text `take` read (`Take.scriptReference`), to cut its video by the transcript; nil when
    /// it read none of them.
    mutating func read(_ words: Range<Int>, of take: Take) -> Range<Int>? {
        guard let finder = text(of: take)?.finder else { return nil }
        let lower = finder.readWord(at: words.lowerBound), upper = finder.readWord(at: words.upperBound)
        return upper > lower ? lower..<upper : nil
    }

    /// `placed` with `stretch` (words now) said again by a newer take: it plays in pieces around it, as around a stretch it jumped over.
    mutating func skipping(_ stretch: Range<Int>, in placed: Placed) -> Placed {
        var placed = placed
        placed.skipped.append(stretch)
        if let finder = text(of: placed.take)?.finder {
            for word in [stretch.lowerBound, stretch.upperBound] where placed.readWords[word] == nil {
                placed.readWords[word] = finder.readWord(at: word)
            }
        }
        return placed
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
