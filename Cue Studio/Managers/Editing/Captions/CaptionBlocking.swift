//
//  CaptionBlocking.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// Caption lines cut again into what shows at once, by a format (`CaptionFormat`): the same words, with the corrections and
/// times they have, grouped anew. A block ends where the speech does (a sentence's end, a long pause), likes to end at a comma
/// or a short pause, never ends on words that lean on the next ("the", "de um", "and") when it can help it without flashing by, never
/// leaves a sentence's last word alone after a block that had to end, and ends before it would take more lines than the format allows
/// in the style's own type at its own size (`CaptionCollectionRenderer.measure`), so nothing shrinks to fit: only a word wider
/// than the whole room, alone in its block, is drawn smaller. A block stays long enough to be read when the silence after it
/// leaves room.
///
/// What a creator decided stays: lines split or joined by hand (`CaptionCue.keepsBlock`) or broken onto a new line by hand
/// (`CaptionCue.lineBreaks`) are left as they are, as are empty lines, and the lines of another recording or with a style of
/// their own are never mixed with the rest. A line whose words aren't all measured by the voice is never shown one word at a
/// time (that would pretend to follow the voice): it gets short phrases, and only it.
nonisolated enum CaptionBlocking {
    /// A silence this long always ends a block.
    static let pauseBreak: TimeInterval = 0.6
    /// A silence this long, like a comma, is where a short phrase likes to end.
    static let softPause: TimeInterval = 0.3
    /// Shortest a block stays when the silence after it leaves room (about 5/6 s, as subtitles do).
    static let shortestBlock: TimeInterval = 0.8
    /// A silence shorter than this between two blocks is closed (subtitles close gaps under about half a second).
    static let linger: TimeInterval = 0.5
    /// A block that has to end never loses the words that lean on the next one when what is left would show for less than this: in
    /// speech without a breath a block lasts only as long as it is said, and it would flash by.
    static let shortestCut: TimeInterval = 0.7
    /// Characters per second a block is given time for, when the silence after it allows (adult subtitles: 17 to 20).
    static let readingSpeed: Double = 20

    /// The frame the format measures in: the take's shape (the type scales with the frame, so any size of it measures alike).
    static func frame(widthOverHeight ratio: Double) -> CGSize {
        CGSize(width: 1080, height: (1080 / max(0.1, ratio)).rounded())
    }

    /// `lines` cut into blocks by `format`, measured in `settings`' type on `frame`.
    static func blocks(_ lines: [CaptionCue], format: CaptionFormat, settings: CaptionSettings, frame: CGSize) -> [CaptionCue] {
        var result: [CaptionCue] = []
        var run: [CaptionCue] = []
        func flush() {
            result += regrouped(run, format: format, settings: settings, frame: frame)
            run = []
        }
        for line in lines {
            if line.keepsBlock || words(of: line).isEmpty || !line.lineBreaks.isEmpty {
                flush()
                result.append(line)
                continue
            }
            // One word goes by the voice's own times: a line whose words aren't all measured (a correction's guess) stays in short
            // phrases on its own, and the lines around it still go one word at a time.
            let timingChanges = format == .oneWord && run.last.map { $0.hasWordTiming != line.hasWordTiming } == true
            if let last = run.last, last.sourceID != line.sourceID || last.lineStyle != line.lineStyle || line.start < last.start || timingChanges {
                flush()
            }
            run.append(line)
        }
        flush()
        return result
    }

    // MARK: - Private

    private struct Token {
        let word: CaptionWord
        /// The line of the run it came from.
        let line: Int
        /// The creator marked it for emphasis (`CaptionCue.emphasis`): it is measured bigger, and its block keeps the mark.
        var isEmphasized = false
        /// That mark is a suggestion (`CaptionCue.suggestedEmphasis`); a suggestion taken away stays away (`declinedEmphasis`).
        var isSuggested = false
        var isDeclined = false
    }

    private static func regrouped(_ run: [CaptionCue], format: CaptionFormat, settings: CaptionSettings, frame: CGSize) -> [CaptionCue] {
        guard !run.isEmpty else { return [] }
        let styled = CaptionCollectionRenderer.styled(settings, for: run[0].lineStyle)
        let tokens = run.enumerated().flatMap { index, line in
            words(of: line).enumerated().map { place, word in
                Token(
                    word: word, line: index, isEmphasized: line.emphasis.contains(place), isSuggested: line.suggestedEmphasis.contains(place),
                    isDeclined: line.declinedEmphasis.contains(place)
                )
            }
        }
        let groups: [Range<Int>]
        if format == .oneWord, run.allSatisfy(\.hasWordTiming) {
            groups = tokens.indices.map { $0..<($0 + 1) }
        } else {
            groups = phrases(tokens, format: format == .oneWord ? .phrase : format, settings: styled, frame: frame)
        }
        var used = Set<UUID>()
        return groups.enumerated().map { position, range in
            let nextStart = position + 1 < groups.count ? tokens[groups[position + 1].lowerBound].word.start : nil
            return cue(tokens[range], nextStart: nextStart, run: run, used: &used)
        }
    }

    /// Where each block of `tokens` ends: after a sentence or a long pause; at a comma or a short pause once a short phrase says
    /// something; and before the next word would make it too wide or too long, without leaving a word that leans on the next.
    private static func phrases(_ tokens: [Token], format: CaptionFormat, settings: CaptionSettings, frame: CGSize) -> [Range<Int>] {
        var groups: [Range<Int>] = []
        var start = 0
        func text(_ range: Range<Int>) -> String { CaptionText.joined(tokens[range].map(\.word.text)) }
        func marks(_ range: Range<Int>) -> Set<Int> { Set(range.filter { tokens[$0].isEmphasized }.map { $0 - range.lowerBound }) }
        /// The words show in one block: few enough lines, and said in little enough time.
        func fits(_ range: Range<Int>) -> Bool {
            // A short phrase takes a second line only so a word isn't left alone on its own.
            let allowed = format == .phrase ? (range.count <= 2 ? 2 : 1) : format.maxLines
            let measured = CaptionCollectionRenderer.measure(text(range), settings: settings, frame: frame, emphasis: marks(range))
            guard measured.map({ $0.lines <= allowed && !$0.overlong }) ?? true else { return false }
            return tokens[range.upperBound - 1].word.end - tokens[range.lowerBound].word.start <= format.longestBlock
        }
        /// Where the block from `start` ends so the words up to `index` that lean on the next one go along with it: as many as lean
        /// in a row ("of the", « de um »), while they fit with it and what stays doesn't flash by (`shortestCut`; a word left alone
        /// needs `shortestBlock`). Nil when there is no such place.
        func endBeforeLeaning(upTo index: Int) -> Int? {
            var end = index + 1
            while end > start, leansOnNext(tokens[end - 1].word.text) { end -= 1 }
            guard end <= index, end > start else { return nil }
            let shown = tokens[end].word.start - tokens[start].word.start
            guard shown >= (end - start > 1 ? shortestCut : shortestBlock) else { return nil }
            return fits(end..<(index + 2)) ? end : nil
        }
        for index in tokens.indices {
            guard index + 1 < tokens.count else {
                groups.append(start..<tokens.count)
                break
            }
            let word = tokens[index].word
            let next = tokens[index + 1].word
            let gap = next.start - word.end
            if endsSentence(word.text) || gap >= pauseBreak {
                groups.append(start..<(index + 1))
                start = index + 1
                continue
            }
            let count = index + 1 - start
            if format == .phrase, count >= 2, isSoftBreak(word.text) || gap >= softPause {
                groups.append(start..<(index + 1))
                start = index + 1
                continue
            }
            if fits(start..<(index + 2)) { continue }
            var end = index + 1
            if let earlier = endBeforeLeaning(upTo: index) {
                end = earlier
            } else if end - start > (leansOnNext(word.text) ? 1 : 2), closesAlone(at: index + 1, in: tokens) {
                // The sentence's last word never stands alone after a block that had to end: it takes the word before it
                // (« شيء جميل. », not « جميل. » on its own; the Arabic store pictures, 20/11).
                end -= 1
            }
            groups.append(start..<end)
            start = end
        }
        return groups.filter { !$0.isEmpty }
    }

    /// The word at `index` is the last before a sure break: the end of the words, a sentence's end, or a long pause after it.
    private static func closesAlone(at index: Int, in tokens: [Token]) -> Bool {
        let word = tokens[index].word
        guard index + 1 < tokens.count else { return true }
        return endsSentence(word.text) || tokens[index + 1].word.start - word.end >= pauseBreak
    }

    /// A block of `tokens`: its words and their times as they were. It shows as long as the line it closes did (or to its last
    /// word), longer when its words need the time to be read (`shortestBlock`, `readingSpeed`) and the silence after it allows,
    /// and up to the next block when only a breath (`linger`) separates them, so a sentence doesn't blink between blocks. The
    /// first block that starts a line keeps that line's identity, so a translation or a pick that pointed at the line points
    /// at where it starts.
    private static func cue(_ tokens: ArraySlice<Token>, nextStart: TimeInterval?, run: [CaptionCue], used: inout Set<UUID>) -> CaptionCue {
        let words = tokens.map(\.word)
        let lines = Array(Set(tokens.map(\.line))).sorted().map { run[$0] }
        let first = words[0]
        let last = words[words.count - 1]
        let text = CaptionText.joined(words.map(\.text))
        let closing = tokens.last.map { run[$0.line] }.flatMap { Self.words(of: $0).last == last ? $0.end : nil }
        let reading = max(shortestBlock, Double(text.count) / readingSpeed)
        var end = max(closing ?? last.end, first.start + reading)
        if let nextStart {
            end = nextStart - last.end < linger ? max(last.end, nextStart) : min(end, nextStart)
        }
        var cue = CaptionCue(
            text: text, start: first.start, end: max(end, first.start + CaptionCue.minimumDuration), words: words,
            origin: lines[0].origin, isRevised: lines.contains(where: \.isRevised),
            needsTimingReview: lines.contains(where: \.needsTimingReview)
        )
        cue.sourceID = lines[0].sourceID
        cue.lineStyle = lines[0].lineStyle
        cue.emphasis = Set(tokens.enumerated().filter { $0.element.isEmphasized }.map(\.offset))
        cue.suggestedEmphasis = Set(tokens.enumerated().filter { $0.element.isEmphasized && $0.element.isSuggested }.map(\.offset))
        cue.declinedEmphasis = Set(tokens.enumerated().filter { $0.element.isDeclined }.map(\.offset))
        if let opened = lines.first(where: { Self.words(of: $0).first == first && !used.contains($0.id) }) {
            cue.id = opened.id
            used.insert(opened.id)
        }
        return cue
    }

    /// A line's words with the times it has: the ones it keeps when they are its text (measured, or estimated once, so cutting
    /// again never moves a guessed time), else its words shared over its time (`CaptionCue.lineWords`).
    private static func words(of line: CaptionCue) -> [CaptionWord] {
        if !line.words.isEmpty, line.words.map(\.text) == CaptionText.words(in: line.text) { return line.words }
        return line.lineWords
    }

    /// A sentence ends with the word (abbreviations like "Dr." and initials don't). An initial is one letter alone: Hindi's « था » is a
    /// letter and its sign, and a Korean syllable (« 네. ») is a word.
    static func endsSentence(_ word: String) -> Bool {
        let trimmed = word.trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’»)]"))
        guard let mark = trimmed.last, ".!?…。！？؟।".contains(mark) else { return false }
        guard mark == "." else { return true }
        let bare = trimmed.dropLast().lowercased()
        if bare.unicodeScalars.count == 1, let letter = bare.first, letter.isLetter, !("가"..."힣").contains(letter) { return false }
        return !abbreviations.contains(String(bare))
    }

    /// A comma, a semicolon, a colon or a dash ends the word: a place a phrase likes to end.
    static func isSoftBreak(_ word: String) -> Bool {
        guard let mark = word.last else { return false }
        return ",;:—–、，؛،".contains(mark)
    }

    /// A word that belongs with the next one (an article, a preposition, a conjunction), in the languages that write them apart.
    /// Before a comma it closes what came before it instead (« Ich schreibe eine Sache auf, die… »).
    static func leansOnNext(_ word: String) -> Bool {
        guard !isSoftBreak(word) else { return false }
        return leaning.contains(word.lowercased().trimmingCharacters(in: .punctuationCharacters).replacing("’", with: "'"))
    }

    private static let abbreviations: Set<String> = [
        "dr", "dra", "sr", "sra", "srta", "mr", "mrs", "ms", "st", "prof", "profa", "vs", "etc", "jr", "mt", "no", "nº", "av", "pág", "डॉ", "प्रो", "पं",
    ]

    /// One list for every language, as a line doesn't say its own. Left out are the words that close a phrase in another one: « mais »
    /// is "more" in Portuguese, « mes » "month" in Spanish, "min" minutes, « men » the English word, "ai" AI. Korean and Hindi hang their
    /// particles after the word, where a line may end; Japanese, Chinese and Thai are cut by width.
    private static let leaning: Set<String> = [
        // English
        "a", "an", "the", "of", "to", "in", "on", "at", "for", "and", "or", "but", "with", "my", "your", "his", "her", "our", "their",
        "from", "by", "into", "than", "because", "if", "its", "without", "between",
        // Portuguese
        "o", "os", "as", "um", "uma", "de", "do", "da", "dos", "das", "em", "no", "na", "nos", "nas", "e", "ou", "que", "para", "por",
        "com", "meu", "minha", "seu", "sua", "pra", "ao", "aos", "à", "às", "num", "numa", "pelo", "pela", "pelos", "pelas", "mas", "porque",
        "se", "sem", "sobre", "entre", "até", "como", "meus", "minhas", "seus", "suas",
        // Spanish
        "el", "la", "los", "las", "una", "del", "y", "con", "mi", "tu", "su", "al", "un", "en", "pero", "sin", "si", "mis", "tus", "sus",
        // French
        "le", "les", "une", "des", "du", "et", "pour", "par", "avec", "au", "aux", "mon", "ma", "ton", "ta", "son", "sa",
        "dans", "sur", "sans", "sous", "chez", "où", "dont", "ne", "ce", "cette", "ces", "leur", "leurs", "tes", "ses", "vos", "d'un", "d'une",
        "qu'un", "qu'une",
        // Italian
        "il", "lo", "gli", "di", "della", "per", "uno", "i", "alla", "alle", "allo", "dal", "dalla", "nel", "nella", "nello", "nelle", "nei",
        "sul", "sulla", "dei", "degli", "delle", "dello", "tra", "fra", "che", "mio", "mia", "tuo", "tua", "suo",
        // German
        "der", "die", "das", "ein", "eine", "und", "oder", "mit", "von", "zu", "im", "für",
        "dem", "den", "einen", "einem", "einer", "eines", "auf", "aus", "bei", "nach", "zum", "zur", "vom", "beim", "ins", "am", "über",
        "unter", "durch", "ohne", "gegen", "dass", "weil", "als", "aber", "mein", "meine", "dein", "deine", "kein", "keine",
        // Dutch
        "het", "een", "van", "op", "te", "met", "voor", "aan", "naar", "om", "uit", "tot", "dat", "bij", "maar", "mijn",
        // Swedish, Danish and Norwegian
        "ett", "ei", "et", "och", "og", "att", "av", "af", "på", "till", "til", "för", "från", "fra", "ved", "som", "å", "eller", "din",
        // Indonesian
        "yang", "dan", "dari", "ke", "untuk", "dengan", "pada", "atau", "tetapi", "tapi", "oleh", "dalam", "karena",
        // Vietnamese
        "và", "của", "các", "những", "một", "cho", "với", "trong", "để", "nhưng", "hoặc", "ở",
        // Turkish
        "bir", "ve", "veya", "ama",
        // Arabic
        "في", "من", "على", "إلى", "الى", "عن", "مع", "أن", "إن", "أو", "ثم", "بين", "عند", "حتى", "لكن",
        // Hindi
        "और", "या", "कि", "एक", "लेकिन",
    ]
}
