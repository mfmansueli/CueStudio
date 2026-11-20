//
//  WordSegmenter.swift
//  Cue Studio
//

import Foundation
import NaturalLanguage

/// Words in languages written without spaces between them (Japanese, Chinese, Thai…), found with
/// the system's dictionaries. Text with spaces never goes through here, so how English or
/// Portuguese is split doesn't change.
nonisolated enum WordSegmenter {
    /// Letters of a script that doesn't separate words with spaces.
    static func isUnspaced(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3005...0x3007, // 々 〆 〇
             0x3040...0x30FF, // Hiragana, Katakana
             0x31F0...0x31FF, // Katakana extensions
             0x3400...0x4DBF, // Han extension A
             0x4E00...0x9FFF, // Han
             0xF900...0xFAFF, // Han compatibility
             0xFF66...0xFF9F, // Half-width Katakana
             0x20000...0x2FA1F, // Han extensions B–F, supplement
             0x0E00...0x0E7F, // Thai
             0x0E80...0x0EFF, // Lao
             0x1000...0x109F, // Myanmar
             0x1780...0x17FF: // Khmer
            true
        default:
            false
        }
    }

    static func containsUnspacedScript(_ text: some StringProtocol) -> Bool {
        text.unicodeScalars.contains(where: isUnspaced)
    }

    /// A full-width punctuation mark of Chinese and Japanese (，。、：！？「」…), which carries its own room: no space goes after or before it.
    static func isFullWidthPunctuation(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3000...0x3004, 0x3008...0x303F, // 、。〈〉「」『』【】〜…
             0xFF01...0xFF0F, 0xFF1A...0xFF20, 0xFF3B...0xFF40, 0xFF5B...0xFF65: // ！（），．：；？［］｛｝～｡｢｣､･
            true
        default:
            false
        }
    }

    /// Whether two words meet without a space: both written without spaces (« 我 » « 能 »), or one is a full-width mark
    /// (« Cue Studio， » « 我能 » read « Cue Studio，␣我能 » with a gap a Chinese reader saw twice, the store pictures, 20/11).
    static func joinsTight(_ last: Unicode.Scalar, _ first: Unicode.Scalar) -> Bool {
        (isUnspaced(last) && isUnspaced(first)) || isFullWidthPunctuation(last) || isFullWidthPunctuation(first)
    }

    /// Words the system's dictionary splits that a creator of this app says whole (« 提词器 » came out « 提|词|器 », and its caption
    /// lit « 词 » alone and broke « 对着提 / 词器读 », the Chinese store pictures, 20/11; Thai's « เทเลพรอมพ์เตอร์ » came out in six
    /// pieces, « เท|เล|พร|อม|พ์|เตอร์ », and its caption lit « พร », the Thai store pictures, 20/11).
    private static let compounds: Set<String> = [
        "提词器", "提詞器", "题词器", "題詞器", "提词机", "提詞機", "提词", "提詞", "读稿机", "讀稿機", "读稿", "讀稿", "念稿", "唸稿", "写稿", "寫稿",
        "口播", "短视频", "短視頻", "自媒体", "自媒體",
        "เทเลพรอมพ์เตอร์", "เทเลพรอมเตอร์", "พรอมพ์เตอร์",
    ]

    /// The most pieces of the dictionary's a word of `compounds` is made of (« เทเลพรอมพ์เตอร์ »: six).
    private static let compoundPieces = 6

    /// The word joiner (U+2060): nothing drawn, and no line break on either side of it.
    private static let wordJoiner = "\u{2060}"

    /// Each word of `compounds` as drawn, the longest first (so « พรอมพ์เตอร์ » never claims the letters of « เทเลพรอมพ์เตอร์ »): its
    /// dictionary pieces with a word joiner between them (« เท⁠เล⁠พร⁠อม⁠พ์⁠เตอร์ »). Between the pieces, not between every letter: a
    /// joiner inside a piece leaves the dictionary a run it can't read, and CoreText broke « อ่า / นบน » before the word (20/11).
    private static let drawnCompounds: [(word: String, drawn: String)] = compounds.sorted { $0.count > $1.count }.map { word in
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = word
        var pieces: [String] = []
        tokenizer.enumerateTokens(in: word.startIndex..<word.endIndex) { range, _ in
            pieces.append(String(word[range]))
            return true
        }
        let joined = pieces.joined() == word ? pieces : word.map(String.init)
        return (word, joined.joined(separator: wordJoiner))
    }

    /// `text` as the prompter draws it: word joiners inside each word of `compounds`, so a line never breaks inside one (the system's
    /// dictionary broke « อ่านบนเทเล / พรอมพ์เตอร์ » on the iPhone's prompter, the Thai store pictures, 20/11). For drawing only:
    /// NLTokenizer stops at a joiner, so words are never counted or found in this text.
    static func keepingWordsWhole(_ text: String) -> String {
        guard containsUnspacedScript(text) else { return text }
        var result = text
        for compound in drawnCompounds where result.contains(compound.word) {
            result = result.replacingOccurrences(of: compound.word, with: compound.drawn)
        }
        return result
    }

    /// Whether a line starting at UTF-16 `offset` of `text` would cut a word of `compounds` in two (the script page's text view asks
    /// before each line break: its dictionary broke « อ่านบนเทเลพร / อมพ์เตอร์ », the Thai store pictures, 20/11).
    static func breaksInsideWord(_ text: NSString, at offset: Int) -> Bool {
        guard offset > 0, offset < text.length,
              let after = Unicode.Scalar(text.character(at: offset)), isUnspaced(after),
              let before = Unicode.Scalar(text.character(at: offset - 1)), isUnspaced(before) || before.properties.isGraphemeExtend
        else { return false }
        for word in compounds {
            let length = (word as NSString).length
            let start = max(0, offset - length + 1), end = min(text.length, offset + length - 1)
            guard end - start >= length else { continue }
            var searched = NSRange(location: start, length: end - start)
            while true {
                let found = text.range(of: word, options: .literal, range: searched)
                guard found.location != NSNotFound else { break }
                if found.location < offset, offset < NSMaxRange(found) { return true }
                searched = NSRange(location: found.location + 1, length: end - found.location - 1)
                guard searched.length >= length else { break }
            }
        }
        return false
    }

    /// Splits a run of letters into words, each with the character offset where it starts in `run`.
    /// A run without unspaced letters is one word.
    /// - Parameter language: the text's language when it's known, so a script and what's heard in
    ///   it are cut with the same dictionary (a few kanji alone could otherwise be read as Chinese).
    static func segments(of run: String, language: CueLanguage? = nil) -> [(word: String, offset: Int)] {
        guard containsUnspacedScript(run) else { return [(run, 0)] }
        let result = wordRanges(in: run, language: language).map { range in
            (String(run[range]), run.distance(from: run.startIndex, to: range.lowerBound))
        }
        return result.isEmpty ? [(run, 0)] : result
    }

    /// Where each dictionary word of `text` is. Punctuation and spaces are left between them.
    static func wordRanges(in text: String, language: CueLanguage? = nil) -> [Range<String.Index>] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        if let language { tokenizer.setLanguage(naturalLanguage(for: language)) }
        var result: [Range<String.Index>] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            result.append(range)
            return true
        }
        return joiningCompounds(result, in: text)
    }

    /// `ranges` with the pieces of a word of `compounds` (side by side, two to `compoundPieces`) made one again, the longest first.
    private static func joiningCompounds(_ ranges: [Range<String.Index>], in text: String) -> [Range<String.Index>] {
        guard ranges.count > 1 else { return ranges }
        var result: [Range<String.Index>] = []
        var index = 0
        while index < ranges.count {
            var joined = ranges[index]
            var next = index + 1
            for last in stride(from: min(index + compoundPieces - 1, ranges.count - 1), through: index + 1, by: -1) {
                let touching = (index..<last).allSatisfy { ranges[$0].upperBound == ranges[$0 + 1].lowerBound }
                let whole = ranges[index].lowerBound..<ranges[last].upperBound
                if touching, compounds.contains(String(text[whole])) {
                    joined = whole
                    next = last + 1
                    break
                }
            }
            result.append(joined)
            index = next
        }
        return result
    }

    private static func naturalLanguage(for language: CueLanguage) -> NLLanguage {
        switch language {
        case .chineseSimplified: .simplifiedChinese
        case .chineseTraditional: .traditionalChinese
        default: NLLanguage(rawValue: language.languageCode)
        }
    }

    /// How many words `text` has: runs of letters and numbers, with unspaced runs split into words.
    static func wordCount(in text: String) -> Int {
        var count = 0
        var run = ""
        func finish() {
            guard !run.isEmpty else { return }
            count += segments(of: run).count
            run = ""
        }
        for character in text {
            if character.isLetter || character.isNumber {
                run.append(character)
            } else {
                finish()
            }
        }
        finish()
        return count
    }

    /// A quick count for judging how much text there is (no word segmentation): words with a letter in them, and two letters to a word in
    /// a script written without spaces.
    static func roughWordCount(of text: String) -> Int {
        if containsUnspacedScript(text) { return text.filter(\.isLetter).count / 2 }
        return text.split(whereSeparator: \.isWhitespace).filter { $0.contains(where: \.isLetter) }.count
    }
}
