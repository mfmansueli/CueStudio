//
//  SpokenLanguageJudge.swift
//  Cue Studio
//

import Foundation

/// Which language a few seconds were spoken in, from how well each language's recognizer understood them. Every limit comes from
/// people's voices (FLEURS and the other readings in `Fixtures/Speech/Human`, four people a language, clean and under noise and
/// music) heard by every recognizer on two iPhone 15 Pro (`SpokenLanguageScoresDeviceTests`, 16/12/2026; LOCALIZATION.md §5).
nonisolated enum SpokenLanguageJudge {
    /// Fewer words than this is a language that heard almost nothing.
    static let minimumWords = 3

    // MARK: - SpeechTranscriber

    /// How much better another language has to be understood to win over the first.
    static let tieMargin = 0.02
    /// How well another language has to be understood to win at all: the language spoken scored 0.87 or more, while a wrong one that
    /// won only because the one spoken wasn't there scored 0.80 at most in its own writing (Portuguese hearing Spanish).
    static let minimumConfidence = 0.85
    /// A language understood well, if not quite `minimumConfidence`, still wins when every other language heard it this much
    /// worse: a Hindi reading scored 0.85 (just under) against English's 0.26 and was kept as Portuguese.
    static let clearConfidence = 0.8
    static let clearMargin = 0.3
    /// The first language is understood from here up: its own speakers scored 0.68 or more in the worst background, 0.82 clean.
    static let understood = 0.75
    /// Under this a recognizer is only guessing at sounds: its own language never scored under 0.68, and English hearing the nine
    /// languages only dictation knows scored 0.41 at most.
    static let foreign = 0.5

    /// How well English has to be understood where the first language made nonsense of the take. People talking freely, with accents
    /// from everywhere, score less than someone reading (sixty of them: 0.65 or more nine times in ten, 0.53 at worst), and English
    /// hearing anyone else never passed 0.55 (Common Voice Spontaneous Speech: German, French, Portuguese, Turkish, Thai, Danish).
    static let englishUnderstood = 0.6

    /// The best understood of the languages the transcriber heard, unless the first is within `tieMargin` of it and was understood
    /// itself; nil when none was understood well (`minimumConfidence`), clearly better than the rest (`clearMargin`), or heard as
    /// English by the first language too (`isEnglish`).
    ///
    /// On an English reading, Spanish's and Portuguese's recognizers wrote English, and Spanish scored 0.92 against English's 0.91.
    /// So one that wrote in another language drops out; one whose writing can't be read stays.
    static func transcribed(_ scores: [CueLanguage: SpokenLanguageScore], first: CueLanguage) -> CueLanguage? {
        let heard = scores.filter { $0.value.engine == .transcriber && $0.value.words >= minimumWords && $0.value.isWrittenIn($0.key) }
        guard let best = heard.max(by: { $0.value.confidence < $1.value.confidence }) else { return nil }
        if let kept = heard[first], kept.confidence >= understood, kept.confidence + tieMargin >= best.value.confidence { return first }
        let runnerUp = heard.filter { $0.key != best.key }.map(\.value.confidence).max() ?? 0
        let clear = best.value.confidence >= clearConfidence && best.value.confidence - runnerUp >= clearMargin
        let isSpoken = best.value.confidence >= minimumConfidence || clear || isEnglish(best.key, best.value, against: scores[first], in: first)
        return isSpoken ? best.key : nil
    }

    /// English, spoken freely or with an accent, on an iPhone in another language: what most takes in a second language are. It's rated
    /// under what someone reading is, but the first language's recognizer either wrote English itself (Portuguese's did in 57 of 60
    /// takes) or understood nothing.
    private static func isEnglish(
        _ best: CueLanguage, _ score: SpokenLanguageScore, against own: SpokenLanguageScore?, in first: CueLanguage
    ) -> Bool {
        guard best.base == .english, first.base != .english, let own else { return false }
        if own.words >= minimumWords, own.writtenIn?.base == .english { return score.confidence >= foreign }
        return score.confidence >= englishUnderstood && (own.words < minimumWords || isForeign(own, in: first))
    }

    // MARK: - DictationTranscriber

    /// How much better another language has to be understood by dictation to win over the first.
    static let dictationTieMargin = 0.03
    /// Words Indonesian's dictation, which rates none of them, has to write in Indonesian to have understood: its own speakers got
    /// 12 to 16 in ten seconds, every other language's 8 at most (Thai's 10 once).
    static let unratedWords = 11

    /// How well dictation has to understand each language to have heard it: between the worst its own speakers scored and the best any
    /// other language did. Dictation is surer in some languages than in others, so each has its own.
    static func dictationLimit(for language: CueLanguage) -> Double {
        switch language.base {
        case .turkish: 0.4 // Its own 0.56 or more (0.78 clean), any other 0.23 at most.
        case .arabic: 0.45 // 0.38 (0.53 clean) · 0.36
        case .thai: 0.55 // 0.66 · 0.44
        case .vietnamese: 0.78 // 0.86 · 0.69 (English)
        case .dutch: 0.6 // 0.50 (0.75 clean) · 0.51 (English)
        case .swedish: 0.42 // 0.29 (0.43 clean) · 0.34, its neighbours 0.52
        case .danish: 0.48 // 0.44 (0.72 clean) · 0.37, its neighbours 0.44
        case .norwegian: 0.48 // 0.35 (0.50 clean) · 0.46, its neighbours 0.58
        case .portugueseBrazil, .italian: 0.62
        case .spanish: 0.75
        case .french: 0.4
        case .german: 0.46
        default: 0.5
        }
    }

    /// The best understood of the languages dictation heard; the first keeps a near tie. Swedish, Danish and Norwegian understand
    /// each other, but each understood its own speakers best, in all twelve readings.
    static func dictated(_ scores: [CueLanguage: SpokenLanguageScore], first: CueLanguage) -> CueLanguage? {
        let heard = scores.filter { hasUnderstood($0.value, in: $0.key) && $0.value.engine == .dictation }
        guard let best = heard.max(by: { $0.value.confidence < $1.value.confidence }) else { return nil }
        if let kept = heard[first], kept.confidence + dictationTieMargin >= best.value.confidence { return first }
        return best.key
    }

    /// The recognizer understood what was said as its own language.
    static func hasUnderstood(_ score: SpokenLanguageScore, in language: CueLanguage) -> Bool {
        guard score.words >= minimumWords, score.isWrittenIn(language) else { return false }
        switch score.engine {
        case .transcriber: return score.confidence >= understood
        case .dictation:
            if language == .indonesian { return score.words >= unratedWords && score.writtenIn == .indonesian }
            return score.confidence >= dictationLimit(for: language)
        }
    }

    /// The original recognizer wrote what it heard in another language than its own: someone speaking a language the iPhone doesn't
    /// list. English's wrote Spanish or Italian for 7 of 36 takes on an iPhone in English only, at 0.50 to 0.66, over `foreign`, and
    /// they were captioned in English nonsense; a recognizer hearing its own language wrote another one in 1 of about 370 takes
    /// (people talking freely and reading, Common Voice and FLEURS, 16 and 17/12/2026). Only for asking: never a reason for another
    /// language to win (`isEnglish`).
    static func wroteAnother(_ score: SpokenLanguageScore, than language: CueLanguage) -> Bool {
        score.engine == .transcriber && score.words >= minimumWords && !score.isWrittenIn(language)
    }

    /// The recognizer heard next to nothing where people were talking: no word, or a couple it was unsure of. English's wrote
    /// nothing for Japanese and Korean readings it can't follow (7 of 40 readings on an iPhone in English only, Common Voice, 18/12/2026) while each
    /// one's own recognizer understood them, and the takes were captioned in English. A couple of words heard well (a short "hi")
    /// still keep the take.
    static func heardAlmostNothing(_ score: SpokenLanguageScore, in language: CueLanguage) -> Bool {
        guard score.words < minimumWords else { return false }
        guard score.words > 0 else { return true }
        switch score.engine {
        case .transcriber: return score.confidence < foreign
        case .dictation: return language != .indonesian && score.confidence < dictationLimit(for: language) * 0.65
        }
    }

    // MARK: - Asking

    /// Nobody won the take, and what the first language made of it is worth asking about before captions are written in it:
    /// nonsense (`isForeign`), another language's writing (`wroteAnother`), next to nothing (`heardAlmostNothing`), or less
    /// than its own speakers are ever heard at (`keptLimit`).
    static func asks(about score: SpokenLanguageScore, in language: CueLanguage) -> Bool {
        if wroteAnother(score, than: language) || heardAlmostNothing(score, in: language) { return true }
        if writesANeighbour(score, in: language) { return false }
        if isForeign(score, in: language) { return true }
        return score.engine == .transcriber && score.words > 0 && score.confidence < keptLimit(for: language, words: score.words)
    }

    /// How well the first language's transcriber has to understand a take nobody won to keep it without asking. English's and
    /// Portuguese's wrote their own language for people speaking another, rated under what their own speakers got: on an iPhone in
    /// English only, English heard Arabic, German, Hindi, Thai, Turkish, Vietnamese… at 0.51 to 0.69 with three words or more and
    /// 0.51 to 0.80 with one or two, where English speakers scored 0.73 or more but for 2 of 27 (0.51 and 0.55); Portuguese heard
    /// English at 0.50 to 0.69, its own speakers at 0.87 or more (Common Voice on the iPhone 15 Pro, 1,368 decisions, 18/12/2026;
    /// the same limits come out of half of the speakers and hold on the other half). Other languages had no one else's speech
    /// kept, and keep `foreign`.
    static func keptLimit(for language: CueLanguage, words: Int) -> Double {
        switch language.base {
        case .english: words < minimumWords ? 0.85 : 0.7
        case .portugueseBrazil: words < minimumWords ? 0.85 : 0.75
        default: foreign
        }
    }

    /// Norwegian's dictation, sure of a few words, writes them as Danish, Dutch, Swedish or French: 4 of 20 Norwegian speakers on an
    /// iPhone in Norwegian (three words at 0.84 to 0.99, Common Voice, 18/12/2026) were asked about. A reason not to ask, never to win.
    private static func writesANeighbour(_ score: SpokenLanguageScore, in language: CueLanguage) -> Bool {
        language.base == .norwegian && score.engine == .dictation && (minimumWords..<6).contains(score.words)
            && score.confidence >= dictationLimit(for: language)
    }

    /// The recognizer heard people talking and made nonsense of it: what was said is in another language. Well under what its own
    /// speakers scored at worst, so a noisy take in the right language is never called foreign.
    static func isForeign(_ score: SpokenLanguageScore, in language: CueLanguage) -> Bool {
        guard score.words >= minimumWords else { return false }
        switch score.engine {
        case .transcriber: return score.confidence < foreign
        case .dictation:
            if language == .indonesian { return score.writtenIn != .indonesian && score.writtenIn != nil }
            return score.confidence < dictationLimit(for: language) * 0.65 || !score.isWrittenIn(language)
        }
    }
}
