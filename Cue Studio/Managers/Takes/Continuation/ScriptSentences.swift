//
//  ScriptSentences.swift
//  Cue Studio
//

import Foundation

/// A script's words and where its sentences start, to say from which word a creator who stopped somewhere goes on.
nonisolated struct ScriptSentences: Sendable {
    /// With at most this many words left, and most of the sentence read, a sentence counts as said: the last word or two of a sentence are
    /// often recognized after Stop, or never.
    static let wordsLeftUnheard = 2
    /// The same for a text that only scrolled, whose word on the line is right to a word or two (`ScriptWords.wordIndex(atOffset:)`).
    static let imprecision = 3
    /// A sentence read for longer than this isn't read again from its start (a text without punctuation is one long sentence).
    static let longestReread = 25
    /// "The whole script" still allows for this many words left, heard or scrolled, never more than a quarter of the script.
    static let wordsLeftAtTheEnd = (heard: 3, scrolled: 15)

    let words: ScriptWords
    /// The first word of each sentence, in order. A paragraph always starts one.
    private let starts: [Int]
    /// Each paragraph as it is said, its cues left out.
    private let paragraphs: [String]

    var count: Int { words.count }

    init(text: String, language: CueLanguage? = nil) {
        let words = ScriptWords(text: text, language: language)
        var starts: [Int] = []
        var paragraphs: [String] = []
        for (index, paragraph) in CueParser.paragraphs(in: text).enumerated() {
            var character = 0
            let all = words.paragraphStarts[index]..<words.paragraphStarts[index + 1]
            let spoken = CueParser.stripCues(paragraph)
            paragraphs.append(spoken)
            for sentence in ScriptParagraphs.sentences(of: spoken) {
                if let word = all.first(where: { words.place(ofWord: $0).character >= character }), starts.last != word { starts.append(word) }
                character += sentence.count
            }
        }
        self.words = words
        self.starts = starts
        self.paragraphs = paragraphs
    }

    /// What is written from `place` to the end of its sentence.
    func opening(at place: ScriptPlace) -> String {
        guard paragraphs.indices.contains(place.paragraph) else { return "" }
        let rest = String(paragraphs[place.paragraph].dropFirst(place.character))
        let opening = (ScriptParagraphs.sentences(of: rest).first ?? rest).trimmingCharacters(in: .whitespaces)
        // A paragraph with no words to say (a [cue] line, stripped): the first sentence of the next one that has some (QA 19/12/2026:
        // Before you edit quoted "“”" for a take from the top of a script that starts with a cue).
        guard opening.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, paragraphs.indices.contains(place.paragraph + 1) else {
            return opening
        }
        return self.opening(at: ScriptPlace(paragraph: place.paragraph + 1, character: 0))
    }

    /// The sentence that holds `word`.
    func sentence(around word: Int) -> Range<Int> {
        let start = starts.last { $0 <= word } ?? 0
        return start..<(starts.first { $0 > word } ?? count)
    }

    /// The word the next take starts at after one that stopped at `word`: the next sentence when this one was as good as said, else this
    /// sentence's start, so a cut never joins two halves of one sentence.
    func next(afterStoppingAt word: Int, heard: Bool) -> Int {
        guard word > 0 else { return 0 }
        guard word < count, !reachesTheEnd(word, heard: heard) else { return count }
        let sentence = sentence(around: word)
        let read = word - sentence.lowerBound
        let left = sentence.upperBound - word
        if read == 0 { return word }
        if left <= (heard ? Self.wordsLeftUnheard : Self.imprecision), read > left { return sentence.upperBound }
        guard TakeContinuation.goesBackToTheSentence, read <= Self.longestReread else { return word }
        return sentence.lowerBound
    }

    /// The word a take that began at `word` really started from: a sentence's start when one is within reach of what the reading line can
    /// tell (`imprecision`), else the word itself, where the creator put the text.
    func start(near word: Int) -> Int {
        starts.filter { abs($0 - word) <= Self.imprecision }.min { abs($0 - word) < abs($1 - word) } ?? min(word, count)
    }

    /// Whether a take that stopped at `word` read the script to its end: generous, as someone who skips a closing "thank you" has the whole
    /// video. A text that only scrolled is allowed its last sentence.
    func reachesTheEnd(_ word: Int, heard: Bool) -> Bool {
        let left = count - word
        guard left > 0 else { return true }
        let allowed = if heard {
            Self.wordsLeftAtTheEnd.heard
        } else {
            word >= (starts.last ?? 0) ? Self.longestReread : Self.wordsLeftAtTheEnd.scrolled
        }
        return left <= min(allowed, count / 4)
    }
}
