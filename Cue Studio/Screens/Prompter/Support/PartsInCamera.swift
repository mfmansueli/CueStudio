//
//  PartsInCamera.swift
//  Cue Studio
//

import Foundation

/// The video being recorded in parts, as the camera shows it (canvas "Partes na câmera", 17/12/2026): the stretches of the script its takes
/// really read, in the script's order and by their share of its words (never paragraphs), and what is still to record. Parts are numbered in
/// the script's order, so filling a gap renumbers the ones after it (decision J); a total is never said before the video is whole.
nonisolated struct PartsInCamera: Equatable, Sendable {
    struct Segment: Equatable, Identifiable, Sendable {
        /// Its first word.
        let start: Int
        let words: Int
        /// A take reads it; else no take says it yet.
        let isRecorded: Bool

        var id: Int { start }
    }

    /// The whole script, in order, with no hole.
    let segments: [Segment]
    let wordCount: Int
    /// Every word is said and the video has two parts or more: "All N parts are in".
    let isWhole: Bool
    /// The part the newest take of the video records, and whether it was a redo (its part has an older try).
    var newest: Newest?

    /// A part by its number in the script's order, and whether a take already reads it (a redo).
    struct PartNumber: Equatable, Sendable {
        let number: Int
        let isAgain: Bool
    }

    struct Newest: Equatable, Sendable {
        let number: Int
        let isRedone: Bool
    }

    var partCount: Int { segments.filter(\.isRecorded).count }

    /// - Parameters:
    ///   - spans: the words each playing part reads, from its first word up to the one the next part goes on from.
    ///   - isWhole: `TakeParts` has nothing left to record and two parts or more.
    init(spans: [Range<Int>], wordCount: Int, isWhole: Bool) {
        self.wordCount = wordCount
        self.isWhole = isWhole
        var segments: [Segment] = []
        var position = 0
        for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            let start = max(position, min(span.lowerBound, wordCount)), end = min(wordCount, span.upperBound)
            if start - position > ScriptSentences.imprecision {
                segments.append(Segment(start: position, words: start - position, isRecorded: false))
            }
            guard end > start else { continue }
            // A gap of a word or two is where one part stopped and the next went on: the part takes it.
            let from = start - position > ScriptSentences.imprecision ? start : position
            segments.append(Segment(start: from, words: end - from, isRecorded: true))
            position = end
        }
        if wordCount - position > ScriptSentences.imprecision {
            segments.append(Segment(start: position, words: wordCount - position, isRecorded: false))
        } else if position < wordCount, let last = segments.popLast() {
            segments.append(Segment(start: last.start, words: wordCount - last.start, isRecorded: last.isRecorded))
        }
        self.segments = segments
    }

    /// The part a take that starts at `word` records: its number in the script's order, and whether a take already reads it (a redo).
    func part(startingAt word: Int) -> PartNumber {
        let recorded = segments.filter(\.isRecorded)
        let isAgain = recorded.contains { abs($0.start - word) <= ScriptSentences.imprecision }
        let before = recorded.filter { $0.start + ScriptSentences.imprecision < word }.count
        return PartNumber(number: before + 1, isAgain: isAgain)
    }

    /// How much of the script a segment is (0...1), for its width in the strip.
    func share(of segment: Segment) -> Double {
        wordCount > 0 ? Double(segment.words) / Double(wordCount) : 0
    }
}
