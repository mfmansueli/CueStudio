//
//  ScriptLanguagePhrases.swift
//  Cue Studio
//

import Foundation

/// What a script's custom language model learns (`ScriptLanguageModel`): each sentence, and every run of a few words in it, so the old
/// recognizer (dictation) expects the script's words in the script's order wherever the creator reads from, after ⤒ or a finger jump too.
nonisolated enum ScriptLanguagePhrases {
    struct Phrase: Equatable, Sendable {
        let text: String
        let count: Int
    }

    /// How often each sentence and each run counts: the whole sentence weighs more than a piece of it.
    static let sentenceCount = 20
    static let runCount = 5
    /// Words in a run.
    static let runLength = 3
    /// A long script stops adding phrases here, so the model stays quick to build.
    static let limit = 600

    static func phrases(in script: String) -> [Phrase] {
        let sentences = sentences(in: script)
        var seen = Set<String>()
        var result: [Phrase] = []
        func add(_ words: ArraySlice<String>, _ count: Int) {
            let text = words.joined(separator: " ")
            guard !text.isEmpty, result.count < limit, seen.insert(text.lowercased()).inserted else { return }
            result.append(Phrase(text: text, count: count))
        }
        for sentence in sentences { add(sentence[...], sentenceCount) }
        for sentence in sentences where sentence.count > runLength {
            for start in 0...(sentence.count - runLength) { add(sentence[start..<(start + runLength)], runCount) }
        }
        return result
    }

    /// The script's sentences as words, without the punctuation around them. A script written without spaces (Thai, Japanese,
    /// Chinese) gives one word per sentence, so it learns whole sentences only.
    static func sentences(in script: String) -> [[String]] {
        var sentences: [[String]] = []
        script.enumerateSubstrings(in: script.startIndex..., options: .bySentences) { sentence, _, _, _ in
            let words = (sentence ?? "")
                .split(whereSeparator: \.isWhitespace)
                .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
                .filter { !$0.isEmpty }
            if !words.isEmpty { sentences.append(words) }
        }
        return sentences
    }
}
