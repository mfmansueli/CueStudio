//
//  SpeechLocaleResolver.swift
//  Cue Studio
//

import Foundation

/// Turns the language Voice Following should listen for into a recognizer and a locale this device
/// supports.
///
/// - A chosen language is recognized in that language and variant only (pt-BR, never pt-PT). When
///   the device can't, the answer is "unavailable", never another language.
/// - A detected language (a script on Auto-detect) is heard in the creator's own regional variant when the recognizer has that
///   region (en-GB over en-US), else in Cue's default for the language. Asked for a region it doesn't have, the recognizer answers
///   with any other, not always the same one (en-TR: en-GB once, en-NZ another time), each a model of its own to download: its pick
///   is only taken when it has neither region.
/// - `SpeechTranscriber` is tried before `DictationTranscriber` for every candidate, so a language
///   it supports is recognized exactly as before. Hindi is the exception: `SpeechTranscriber` writes
///   it in Latin letters, so a script in Devanagari is heard by `DictationTranscriber` first (which
///   writes Devanagari), and one written in Latin letters by `SpeechTranscriber` first.
nonisolated struct SpeechLocaleResolver: Sendable {
    let catalog: SpeechLocaleCatalog

    init(catalog: SpeechLocaleCatalog = AppleSpeechLocaleCatalog()) {
        self.catalog = catalog
    }

    /// - Parameter scriptText: what will be read, so the recognizer writes in the same letters.
    func resolve(_ request: SpeechLanguageRequest, scriptText: String = "") async -> Result<SpeechRoute, SpeechUnavailableReason> {
        guard let target = Self.target(for: request) else { return .failure(.unknownLanguage) }
        var anyEngine = false
        let text: String = if case .detect(let detected, _) = request { detected } else { scriptText }
        for engine in Self.engines(for: target.language, scriptText: text) {
            guard await catalog.isAvailable(engine) else { continue }
            anyEngine = true
            var ofAnotherRegion: Locale?
            for candidate in target.candidates {
                guard let supported = await catalog.supportedLocale(equivalentTo: candidate, engine: engine),
                      target.accepts(supported) else { continue }
                if target.isDetected, supported.region != candidate.region {
                    ofAnotherRegion = ofAnotherRegion ?? supported
                    continue
                }
                return .success(SpeechRoute(engine: engine, locale: supported, language: target.language))
            }
            if let ofAnotherRegion { return .success(SpeechRoute(engine: engine, locale: ofAnotherRegion, language: target.language)) }
        }
        guard anyEngine else { return .failure(.noRecognition) }
        if let language = target.language, !target.isDetected {
            return .failure(.unsupported(language))
        }
        return .failure(.unsupportedDetected(target.name))
    }

    // MARK: - Engines

    /// The letters to hear `request` in where nothing is written yet (a take without a script, an idea dictated into an empty card):
    /// the language's own, so Hindi comes back in Devanagari rather than in Latin letters. All 15 Hindi takes without a script were
    /// captioned in Latin letters (Common Voice on an iPhone 15 Pro, 17/12/2026; LOCALIZATION.md §5).
    static func writing(of script: String, for request: SpeechLanguageRequest) -> String {
        guard script.allSatisfy(\.isWhitespace), case .language(let language) = request else { return script }
        return language.nativeName
    }

    /// The order the recognizers are tried in.
    static func engines(for language: CueLanguage?, scriptText: String) -> [SpeechEngine] {
        guard language == .hindi, scriptText.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) else {
            return [.transcriber, .dictation]
        }
        return [.dictation, .transcriber]
    }

    // MARK: - Candidates

    /// What to ask the recognizers for, in order, and which of their answers count.
    struct Target: Equatable {
        let candidates: [Locale]
        let language: CueLanguage?
        let languageCode: String
        let isDetected: Bool

        func accepts(_ locale: Locale) -> Bool {
            if let language, !isDetected { return language.accepts(locale) }
            guard locale.language.languageCode?.identifier == languageCode else { return false }
            // Chinese is two writing systems: a script in Traditional characters is never heard as Simplified.
            if let language, language.isChinese { return language.accepts(locale) }
            return true
        }

        var name: String {
            language?.localizedName
                ?? (InterfaceLocale.current ?? .current).localizedString(forLanguageCode: languageCode)
                ?? languageCode
        }
    }

    static func target(for request: SpeechLanguageRequest) -> Target? {
        switch request {
        case .language(let language):
            return Target(candidates: [language.speechLocale], language: language, languageCode: language.languageCode, isDetected: false)
        case .detect(let text, let systemLanguages):
            let detected = LanguageDetector.dominantLanguage(in: text, preferring: systemLanguages)
                ?? (text.isEmpty ? systemLanguages.first.map { Locale.Language(identifier: $0) } : nil)
            guard let code = detected?.languageCode?.identifier else { return nil }
            // The language, never a regional variant of it (an empty text reads the iPhone's first language, "pt-PT"): the
            // creator's variant is a candidate below, and Cue's default for the language stays the fallback.
            let language = detected.flatMap(CueLanguage.matching(language:))?.base
            // The creator's own variants of the detected language come first (en-GB over en-US), but only
            // ones in the writing system the text uses.
            var candidates = systemLanguages
                .map { Locale(identifier: $0) }
                .filter { $0.language.languageCode?.identifier == code && (language?.isChinese != true || language?.accepts($0) == true) }
            // Latin America's Spanish without a model of its own country is heard in Mexico's, not in Spain's.
            if language == .spanish, candidates.contains(where: { $0.region.map(Self.isLatinAmerican) ?? false }) {
                candidates.append(CueLanguage.spanishMexico.speechLocale)
            }
            if let language { candidates.append(language.speechLocale) }
            candidates.append(Locale(identifier: code))
            var seen = Set<String>()
            candidates = candidates.filter { seen.insert($0.identifier(.bcp47)).inserted }
            return Target(candidates: candidates, language: language, languageCode: code, isDetected: true)
        }
    }

    private static func isLatinAmerican(_ region: Locale.Region) -> Bool {
        region.identifier == "419" || region.continent?.identifier == "019"
    }
}
