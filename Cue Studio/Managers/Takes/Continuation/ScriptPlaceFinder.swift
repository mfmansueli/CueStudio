//
//  ScriptPlaceFinder.swift
//  Cue Studio
//

import Foundation

/// Finds a word of the text a take read in the script as it is now. The two texts are lined up word by word (`WordAlignment`), so what was
/// added, cut or corrected elsewhere never moves the place; where the words around it are gone too, there is no place to trust.
nonisolated struct ScriptPlaceFinder: Sendable {
    /// Words looked at on each side of a place.
    static let reach = 8

    private let read: [String]
    private let now: [String]
    /// For each word of the text read, its word now; nil when the texts are the same.
    private let matches: [Int: Int]?

    init(read: ScriptWords, now: ScriptWords) {
        self.read = read.tokens
        self.now = now.tokens
        if read.tokens == now.tokens {
            matches = nil
        } else {
            let found = WordAlignment.reliable(WordAlignment.matches(read.tokens, now.tokens), keys: read.tokens)
            matches = Dictionary(found.map { ($0.first, $0.second) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// Where a take that stopped before `word` goes on: right after the last word read, so words written in since are read too.
    func end(before word: Int) -> Int? {
        find(word) { matches in
            if let previous = matches[word - 1] { return previous + 1 }
            if let same = matches[word] { return same }
            return after(word, in: matches) ?? before(word, in: matches)
        }
    }

    /// Where a take that started at `word` starts now.
    func start(at word: Int) -> Int? {
        find(word) { matches in
            matches[word] ?? before(word, in: matches) ?? after(word, in: matches)
        }
    }

    /// How much of what was read from `words` is still in the script, from 0 to 1: a passage rewritten since reads less than half.
    func kept(_ words: Range<Int>) -> Double {
        guard let matches, !words.isEmpty else { return 1 }
        return Double(words.count { matches[$0] != nil }) / Double(words.count)
    }

    /// The word of the text read that stands where `word` of the script now is: right after the last word read before it.
    func readWord(at word: Int) -> Int {
        guard let matches else { return min(word, read.count) }
        return matches.filter { $0.value < word }.map(\.key).max().map { $0 + 1 } ?? 0
    }

    /// Runs of more than `longer` words now inside `span` that none of the words read (`read`) stand for: written into a passage after it
    /// was recorded, so no take says them. None when the texts are the same.
    func added(in span: Range<Int>, read words: Range<Int>, longerThan longer: Int) -> [Range<Int>] {
        guard let matches, !span.isEmpty else { return [] }
        let said = Set(words.compactMap { matches[$0] })
        var runs: [Range<Int>] = []
        var start: Int?
        for word in span.lowerBound...span.upperBound {
            let isNew = word < span.upperBound && !said.contains(word)
            if isNew, start == nil { start = word }
            if !isNew, let from = start {
                if word - from > longer { runs.append(from..<word) }
                start = nil
            }
        }
        return runs
    }

    private func find(_ word: Int, _ place: ([Int: Int]) -> Int?) -> Int? {
        guard let matches else { return min(word, now.count) }
        guard word > 0 else { return 0 }
        let before = max(0, word - Self.reach)..<min(read.count, word), after = min(read.count, word)..<min(read.count, word + Self.reach)
        guard holds(before, in: matches) || holds(after, in: matches) else { return nil }
        return place(matches)
    }

    /// The words on one side of a place are still there: three in four of them. One side is enough: rewriting the next part, or the one just
    /// read, leaves the other.
    private func holds(_ side: Range<Int>, in matches: [Int: Int]) -> Bool {
        let kept = side.count { matches[$0] != nil }
        return kept >= min(3, read.count) && kept * 4 >= side.count * 3
    }

    /// Right after the nearest word before `word` that is still there.
    private func after(_ word: Int, in matches: [Int: Int]) -> Int? {
        (max(0, word - Self.reach)..<max(0, min(word, read.count))).last { matches[$0] != nil }.flatMap { matches[$0] }.map { $0 + 1 }
    }

    /// The nearest word after `word` that is still there.
    private func before(_ word: Int, in matches: [Int: Int]) -> Int? {
        (min(word, read.count)..<min(read.count, word + Self.reach)).first { matches[$0] != nil }.flatMap { matches[$0] }
    }
}
