//
//  CaptionText.swift
//  Cue Studio
//

import Foundation

/// Words to caption text and back, for languages written with spaces and without (Japanese,
/// Chinese, Thai): no space is put between two words written without them.
nonisolated enum CaptionText {
    /// The words as one line.
    static func joined(_ words: [String]) -> String {
        var line = ""
        for word in words where !word.isEmpty {
            if let last = line.unicodeScalars.last, let first = word.unicodeScalars.first,
               !WordSegmenter.joinsTight(last, first) {
                line += " "
            }
            line += word
        }
        return line
    }

    /// The words as one line, going on a new line after each word whose index is in `breaks` (a line break the creator put in,
    /// Caption › Line break) instead of the space, or where no space would go.
    static func joined(_ words: [String], breaks: Set<Int>) -> String {
        guard !breaks.isEmpty else { return joined(words) }
        var line = ""
        for (index, word) in words.enumerated() where !word.isEmpty {
            if index > 0, breaks.contains(index - 1) {
                line += "\n"
            } else if let last = line.unicodeScalars.last, let first = word.unicodeScalars.first,
                      !WordSegmenter.joinsTight(last, first) {
                line += " "
            }
            line += word
        }
        return line
    }

    /// The words of `line` after which it goes on a new line (where it has a line break), counted as `words(in:)` counts them.
    static func breaks(in line: String, language: CueLanguage? = nil) -> Set<Int> {
        let parts = line.components(separatedBy: "\n")
        guard parts.count > 1 else { return [] }
        var breaks = Set<Int>()
        var count = 0
        for part in parts.dropLast() {
            count += words(in: part, language: language).count
            if count > 0 { breaks.insert(count - 1) }
        }
        return breaks
    }

    /// A line split into words: at spaces, and runs written without spaces into dictionary words
    /// that keep their punctuation (`WordTokenizer.displayWords`).
    static func words(in line: String, language: CueLanguage? = nil) -> [String] {
        WordTokenizer.displayWords(in: line, language: language)
    }

    /// Whether `line` is Vietnamese, which writes each syllable apart (« ý tưởng » is one word): its letters ơ and ư, or a vowel
    /// with a mark only Vietnamese uses (Latin Extended Additional, ạ to ỹ). ê, ô, â or ă alone are French, Portuguese or Romanian too.
    static func writesSyllablesApart(_ line: String) -> Bool {
        line.precomposedStringWithCanonicalMapping.unicodeScalars.contains {
            "ơưƠƯ".unicodeScalars.contains($0) || (0x1EA0...0x1EF9).contains($0.value)
        }
    }

    /// How many words `words` (of `line`) count when a short sentence is balanced onto two lines: Vietnamese counts its syllables
    /// two to a word, or « Có ý tưởng là tốt. » was balanced as five words onto three lines and split « ý tưởng ».
    static func balanceCount(_ words: [String], in line: String) -> Int {
        writesSyllablesApart(line) ? (words.count + 1) / 2 : words.count
    }

    /// Where `line`, written without spaces (Japanese, Chinese), may go on a new line between phrases: the UTF-16 offset after
    /// each of its `words` that the next one doesn't hang on. A word hangs on the one before it when it's only punctuation or, in
    /// Japanese, two kana at most (a particle or an ending: が, の, は, て, ます), so « アイデアが浮かぶのは » stays whole. Empty for a line
    /// with spaces or words that don't spell it.
    static func phraseEnds(_ words: [String], in line: String) -> [Int] {
        guard words.count > 1, !line.contains(where: \.isWhitespace), words.joined() == line else { return [] }
        var ends: [Int] = []
        var offset = 0
        for (index, word) in words.enumerated().dropLast() {
            offset += word.utf16.count
            if !hangs(words[index + 1]) { ends.append(offset) }
        }
        return ends
    }

    private static func hangs(_ word: String) -> Bool {
        let scalars = word.unicodeScalars
        if scalars.allSatisfy({ CharacterSet.punctuationCharacters.contains($0) || CharacterSet.symbols.contains($0) }) { return true }
        return word.count <= 2 && scalars.allSatisfy { (0x3041...0x309F).contains($0.value) }
    }

    /// How long a line reads, in characters (spaces left out), for breaking lines evenly.
    static func length(_ words: [String]) -> Int {
        words.reduce(0) { $0 + $1.count }
    }

    /// `word` without the ellipsis a recognizer ends a stretch of speech with when the sentence
    /// carries on in the next one ("interessante..." → "interessante"). Empty when the word was
    /// only the ellipsis. A single period, a comma or a question mark stays, and so does an
    /// ellipsis the creator wrote (corrections never go through here).
    static func withoutContinuation(_ word: String) -> String {
        var end = word.endIndex
        var dots = 0
        while end > word.startIndex {
            let previous = word.index(before: end)
            if word[previous] == "…" {
                end = previous
                dots = 0
            } else if word[previous] == "." {
                end = previous
                dots += 1
            } else {
                break
            }
        }
        // Dots alone are a period; two or more (or a "…" among them) are a continuation.
        let trailing = word[end...]
        guard trailing.contains("…") || dots >= 2 else { return word }
        return String(word[..<end])
    }
}
