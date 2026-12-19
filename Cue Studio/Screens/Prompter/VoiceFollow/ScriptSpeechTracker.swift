//
//  ScriptSpeechTracker.swift
//  Cue Studio
//

import Foundation

/// Follows a reading of the script. Each time the transcription changes, the latest words heard
/// are aligned with the words around the current position, and `position` moves to the word after
/// the last one read.
///
/// The alignment tolerates misheard words, a word still being said and skipped lines. It never
/// moves back on its own (re-reading a sentence just holds the text), and talk that isn't in the
/// script matches nothing, so the text waits.
nonisolated struct ScriptSpeechTracker: Equatable, Sendable {
    let words: [String]
    /// The language it's read in: what's heard is cut into words the way the script was
    /// (`ScriptWords(text:language:)`).
    let language: CueLanguage?
    /// Index of the next word to read; `words.count` once the whole script has been read.
    private(set) var position = 0
    /// Put somewhere new (⤒, a finger) and not moved since: the first move stays near the guide unless the reading agrees at length.
    private var settling = false
    /// Where the text was before it was put somewhere new, and the words just past it the creator may already have said: late words of
    /// that reading land there, so a first move into it needs the reading to agree at length too.
    private var leftBehind: ClosedRange<Int>?
    /// What an exact match of each script word is worth (`exactMatch`, or `commonMatch` for the words
    /// the script keeps repeating: its "the", "de", "e").
    private let weights: [Int]

    /// Recent words heard that take part in a match: enough context to tell repeated phrases apart.
    private static let heardWindow = 8
    /// Already-read words the match may overlap, so the context of what was just read counts.
    private static let lookBehind = 6
    /// How far ahead a match may land (a skipped sentence or two).
    private static let lookAhead = 60
    /// After the text is put somewhere new, the creator reads on from the guide. The recognizer can still hand over a few words of
    /// what was read before the jump (the old recognizer, dictation, reports them late and timed loosely: iPad Pro, 18/12/2026), and
    /// those matched where they were read and ran the text back there. So the first move after a reset lands within this many words,
    /// unless as many words as `settledAgreement` asks for agree in order (a creator who really reads on somewhere else).
    private static let settlingReach = 12
    private static let settledAgreement = 5 * exactMatch
    /// How far past the old place the creator may have read before the jump: the tracker trails the voice by a word or two, and the
    /// recognizer reports up to a second late (iPhone 18 Pro Max, dictation in tr-TR, 18/12/2026: stopped at word 10 of 22, the last
    /// words before ⤒ arrived after it and ran the text back to word 11, inside `settlingReach` of the top).
    private static let lateReach = 10

    private static let exactMatch = 2
    /// A word that appears this many times in the script is common in it.
    private static let commonRepeats = 3
    /// Exact matches of common words count for less, so a lone one never moves the text: talk that
    /// isn't in the script ("so", "and", "the" while the creator thinks aloud) matches them anywhere, and
    /// scattered ones used to add up to a jump of dozens of words. Reading the script in order still
    /// finds its rarer words, which carry the match. Measured on synthetic readings with off-script
    /// filler (`VoiceFollowingRobustnessTests`): the text ended up to 47 words ahead of the reader (95th
    /// percentile, English) before, 4 after, with a clean reading still followed to the end.
    private static let commonMatch = 1
    private static let closeMatch = 1
    private static let mismatch = -1
    private static let gap = -1

    init(words: [String], language: CueLanguage? = nil) {
        self.words = words
        self.language = language
        var counts: [String: Int] = [:]
        for word in words { counts[word, default: 0] += 1 }
        weights = words.map { counts[$0, default: 0] >= Self.commonRepeats ? Self.commonMatch : Self.exactMatch }
        Self.trace("CUE TRACKER new · \(words.count) words")
    }

    mutating func reset(to position: Int) {
        let old = self.position
        self.position = min(max(0, position), words.count)
        settling = true
        // Only a jump leaves a place behind; the old place's words just ahead of the new one are the new reading's.
        let lower = max(old - 2, self.position + 5)
        let upper = old + Self.lateReach
        leftBehind = abs(old - self.position) > 4 && lower <= upper ? lower...upper : nil
        Self.trace("CUE TRACKER reset \(old) → \(self.position) · left behind \(leftBehind.map { "\($0)" } ?? "-")")
    }

    /// Takes the transcription so far (only its last words matter). Returns true when the
    /// position moved.
    @discardableResult
    mutating func hear(_ transcript: String) -> Bool {
        let heard = Array(ScriptWords.tokens(in: transcript, language: language).suffix(Self.heardWindow))
        guard !heard.isEmpty, position < words.count else { return false }
        let window = max(0, position - Self.lookBehind)..<min(words.count, position + Self.lookAhead)
        guard let lastRead = bestMatch(for: heard, in: window), lastRead + 1 > position else { return false }
        Self.trace("CUE TRACKER move \(position) → \(lastRead + 1) · settling \(settling) · heard …\(heard.suffix(4).joined(separator: " "))")
        position = lastRead + 1
        settling = false
        return true
    }

    // MARK: - Alignment

    /// Local alignment (Smith–Waterman) of the heard words against the window, anchored at the
    /// newest word heard. Returns the index of the script word it ends on, or nil when nothing
    /// matches convincingly for the distance it would move.
    private func bestMatch(for heard: [String], in window: Range<Int>) -> Int? {
        let script = Array(words[window])
        let worth = Array(weights[window])
        var previous = [Int](repeating: 0, count: script.count + 1)
        for word in heard {
            var row = [Int](repeating: 0, count: script.count + 1)
            for column in 1...script.count {
                let diagonal = previous[column - 1] + Self.similarity(word, script[column - 1], exact: worth[column - 1])
                row[column] = max(0, diagonal, previous[column] + Self.gap, row[column - 1] + Self.gap)
            }
            previous = row
        }
        // The last row ends on the newest heard word, so the match reflects where the reader is now.
        let mayBeLate = settling && heard.last.map(saidAtThePlaceLeft) == true
        var best: (index: Int, score: Int)?
        for column in 1...script.count where previous[column] > 0 {
            let index = window.lowerBound + column - 1
            let score = previous[column]
            guard score >= Self.requiredScore(forMovingBy: index + 1 - position) else { continue }
            if settling, score < Self.settledAgreement {
                guard index + 1 - position <= Self.settlingReach, leftBehind?.contains(index + 1) != true else { continue }
                // After a jump, one word alone may be a late one from before it ("á" of "área" in es-ES, reported alone as the cut
                // dropped the rest): a word the old place has (or begins) needs a second one agreeing. Any other moves at once, so
                // the first word after a mode switch isn't held.
                if mayBeLate, score < 2 * Self.exactMatch { continue }
            }
            if let current = best {
                let isCloser = abs(index + 1 - position) < abs(current.index + 1 - position)
                guard score > current.score || (score == current.score && isCloser) else { continue }
            }
            best = (index, score)
        }
        return best?.index
    }

    /// The old place has `heard`, or a word it begins: it may have been said there, before the text was put somewhere new.
    private func saidAtThePlaceLeft(_ heard: String) -> Bool {
        guard let leftBehind, !heard.isEmpty else { return false }
        let place = max(0, leftBehind.lowerBound - 1)..<min(words.count, leftBehind.upperBound)
        return place.contains { words[$0].hasPrefix(heard) }
    }

    /// A word or two ahead needs one match; bigger jumps need more agreement, so a stray common
    /// word ("the") can't pull the text far ahead.
    private static func requiredScore(forMovingBy distance: Int) -> Int {
        switch distance {
        case ...4: exactMatch
        case ...20: 2 * exactMatch
        default: 3 * exactMatch
        }
    }

    private static func similarity(_ heard: String, _ word: String, exact: Int) -> Int {
        if heard == word { return exact }
        // A word still being said ("teleprom") or heard slightly off ("colour" for "color").
        if heard.count >= 3, word.hasPrefix(heard) { return closeMatch }
        if min(heard.count, word.count) >= 4, editDistance(heard, word) <= (word.count >= 8 ? 2 : 1) {
            return closeMatch
        }
        return mismatch
    }

    private static func editDistance(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs), b = Array(rhs)
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var row = [i] + [Int](repeating: 0, count: b.count)
            for j in 1...b.count {
                row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            previous = row
        }
        return previous[b.count]
    }

    // MARK: - Trace

    #if DEBUG
    /// Device tests (`CUE_SPEECH_TRACE`): each reset and each move, to tell which path let a late word through.
    private static let traces = ProcessInfo.processInfo.environment["CUE_SPEECH_TRACE"] != nil
    #endif

    private static func trace(_ line: @autoclosure () -> String) {
        #if DEBUG
        guard traces else { return }
        FileHandle.standardError.write(Data((line() + "\n").utf8))
        #endif
    }

}
