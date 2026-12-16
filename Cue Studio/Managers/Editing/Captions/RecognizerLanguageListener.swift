//
//  RecognizerLanguageListener.swift
//  Cue Studio
//

import AVFoundation
import Speech

/// Rates a language on its recognizer's own confidence in each word: `SpeechTranscriber`'s where it knows the language, else the
/// system dictation's (nine of Cue's languages on an iPhone, all of them on a device without `SpeechTranscriber`). What it wrote is
/// read for its language too (`SpokenLanguageScore.writtenIn`). Measured on two iPhone 15 Pro: 0.2 to 1.3 s a language for ten
/// seconds of speech; the limits are `SpokenLanguageJudge`'s.
nonisolated struct RecognizerLanguageListener: SpokenLanguageListening {
    var resolver = SpeechLocaleResolver()

    func engine(for language: CueLanguage) async -> SpeechEngine? {
        guard case .success(let route) = await resolver.resolve(.language(language)) else { return nil }
        return route.engine
    }

    func score(
        of clip: URL, in language: CueLanguage, mayDownload: Bool, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageScore? {
        guard case .success(let route) = await resolver.resolve(.language(language)) else { return nil }
        return try await RecognizerLimit.waitingForRoom {
            try await score(of: clip, in: language, through: route, mayDownload: mayDownload, progress: progress)
        }
    }

    private func score(
        of clip: URL, in language: CueLanguage, through route: SpeechRoute, mayDownload: Bool, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageScore? {
        switch route.engine {
        case .transcriber:
            let module = SpeechTranscriber(
                locale: route.locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.transcriptionConfidence]
            )
            guard let heard = try await hear(
                clip, with: module, results: module.results, route: route, mayDownload: mayDownload, progress: progress, text: { $0.text }
            ) else { return nil }
            return Self.score(heard, language: language, engine: .transcriber)
        case .dictation:
            let module = DictationTranscriber(
                locale: route.locale, contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.transcriptionConfidence]
            )
            guard let heard = try await hear(
                clip, with: module, results: module.results, route: route, mayDownload: mayDownload, progress: progress, text: { $0.text }
            ) else { return nil }
            return Self.score(heard, language: language, engine: .dictation)
        }
    }

    /// What a recognizer wrote, and the confidence of each piece it rated.
    struct Heard: Sendable {
        var text = ""
        var confidences: [Double] = []
    }

    static func score(_ heard: Heard, language: CueLanguage, engine: SpeechEngine) -> SpokenLanguageScore? {
        let confidence = heard.confidences.isEmpty ? 0 : heard.confidences.reduce(0, +) / Double(heard.confidences.count)
        switch engine {
        case .transcriber:
            guard !heard.confidences.isEmpty else { return SpokenLanguageScore(confidence: 0, words: 0) }
            return SpokenLanguageScore(
                confidence: confidence, words: heard.confidences.count, writtenIn: writtenIn(heard.text, heardIn: language)
            )
        case .dictation:
            // It rates whole phrases, so the words are counted in what it wrote (Thai and Japanese have no spaces between them).
            let words = CaptionText.words(in: heard.text, language: language).count { word in word.contains { $0.isLetter || $0.isNumber } }
            // Indonesian's gives no confidence at all and is judged by its words; another language's without it can't be judged.
            guard !heard.confidences.isEmpty || words == 0 || language == .indonesian else { return nil }
            return SpokenLanguageScore(
                confidence: confidence, words: words, writtenIn: words == 0 ? nil : writtenIn(heard.text, heardIn: language), engine: .dictation
            )
        }
    }

    private func hear<Results: AsyncSequence & Sendable>(
        _ clip: URL, with module: any SpeechModule, results: Results, route: SpeechRoute, mayDownload: Bool,
        progress: (@Sendable (CaptionProgress) -> Void)?, text: @escaping @Sendable (Results.Element) -> AttributedString
    ) async throws -> Heard? where Results.Element: Sendable {
        // The system holds only a few languages at a time: take a place before asking for the model (a model on the iPhone reads
        // as not installed while it has no place).
        await SpeechLocaleReservation.reserve(route.locale)
        guard try await SpeechModelInstaller.install(module, mayDownload: mayDownload, progress: progress) else { return nil }
        try Task.checkCancellation()
        let collector = Task {
            var heard = Heard()
            for try await result in results {
                let text = text(result)
                heard.text += String(text.characters) + " "
                for run in text.runs where !String(text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if let confidence = run.transcriptionConfidence { heard.confidences.append(confidence) }
                }
            }
            return heard
        }
        let analyzer = SpeechAnalyzer(modules: [module])
        do {
            try await withTaskCancellationHandler {
                if let last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: clip)) {
                    try await analyzer.finalizeAndFinish(through: last)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
            } onCancel: {
                collector.cancel()
                Task { await analyzer.cancelAndFinishNow() }
            }
            try Task.checkCancellation()
        } catch {
            collector.cancel()
            throw error
        }
        return try await collector.value
    }

    /// How sure Natural Language must be that text in Latin letters is English, for a recognizer whose language has letters of its
    /// own: English reads 1.00, Hindi written in them 0.6 at most, with half of its words English ones.
    private static let englishCertainty = 0.9

    /// The language `text`, written by `language`'s recognizer, is in; nil when that can't be read. Hindi's recognizer writes Hindi
    /// in Latin letters ("apni sarkar ke alawa…"), which Natural Language reads as Indonesian or Vietnamese, so there only English
    /// is told apart (it understood an English reading as well as its own: 0.90 to 0.98). Japanese's, Korean's, Chinese's, Arabic's
    /// and Thai's write their own letters: Latin ones are another language's words.
    static func writtenIn(_ text: String, heardIn language: CueLanguage) -> CueLanguage? {
        let isLatin = { (scalar: Unicode.Scalar) in scalar.value < 0x250 }
        let letters = text.unicodeScalars.filter(\.properties.isAlphabetic)
        let ownLetters = language.nativeName.unicodeScalars.filter(\.properties.isAlphabetic)
        guard !ownLetters.allSatisfy(isLatin), !letters.isEmpty, letters.count(where: isLatin) * 2 > letters.count else {
            return LanguageDetector.language(in: text)
        }
        if language == .hindi { return LanguageDetector.isEnglish(text, certainty: englishCertainty) ? .english : nil }
        return LanguageDetector.language(in: text) ?? .english
    }
}
