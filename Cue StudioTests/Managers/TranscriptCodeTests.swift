//
//  TranscriptCodeTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The code a transcript is kept under (`CaptionTranscriber.transcriptCode(for:code:)`): the language, Chinese with its writing
/// system, and a regional variant Cue has with its region, so captions never reuse what was heard in another variant.
@Suite("Transcript code")
struct TranscriptCodeTests {
    private func code(heardIn identifier: String, language: CueLanguage?) -> String {
        let locale = Locale(identifier: identifier)
        let route = SpeechRoute(engine: .transcriber, locale: locale, language: language)
        return CaptionTranscriber.transcriptCode(for: route, code: locale.language.languageCode?.identifier ?? "en")
    }

    @Test func aRegionalVariantKeepsItsRegion() {
        #expect(code(heardIn: "pt-PT", language: .portuguesePortugal) == "pt-PT")
        #expect(code(heardIn: "en-GB", language: .englishUK) == "en-GB")
        #expect(code(heardIn: "es-MX", language: .spanishMexico) == "es-MX")
        #expect(code(heardIn: "fr-CA", language: .frenchCanada) == "fr-CA")
        // On Auto-detect the route names the language; the locale it was heard in says the variant.
        #expect(code(heardIn: "pt-PT", language: .portugueseBrazil) == "pt-PT")
        #expect(code(heardIn: "en_GB", language: .english) == "en-GB")
    }

    /// The twenty languages keep the code they had, and a region Cue has no variant for is its language.
    @Test func everyOtherLanguageIsItsLanguage() {
        #expect(code(heardIn: "pt-BR", language: .portugueseBrazil) == "pt")
        #expect(code(heardIn: "en-US", language: .english) == "en")
        #expect(code(heardIn: "es-ES", language: .spanish) == "es")
        #expect(code(heardIn: "fr-FR", language: .french) == "fr")
        #expect(code(heardIn: "en-AU", language: .english) == "en")
        #expect(code(heardIn: "es-US", language: .spanish) == "es")
        #expect(code(heardIn: "de-DE", language: .german) == "de")
        #expect(code(heardIn: "zh-TW", language: .chineseTraditional) == "zh-Hant")
        #expect(code(heardIn: "zh-CN", language: .chineseSimplified) == "zh-Hans")
    }

    /// What a transcript's code reads back as: its variant, and a "pt" saved before the variants as Brazil's.
    @Test func aTranscriptCodeReadsBackAsItsLanguage() {
        #expect(CueLanguage.matching(languageCode: "pt-PT") == .portuguesePortugal)
        #expect(CueLanguage.matching(languageCode: "pt") == .portugueseBrazil)
        #expect(CueLanguage.matching(languageCode: "en-GB") == .englishUK)
        #expect(CueLanguage.matching(languageCode: "es") == .spanish)
        #expect(TakeTranscript(words: [], languageCode: "pt-PT").spokenLanguage == "pt")
        #expect(TakeTranscript(words: [], languageCode: "zh-Hant").spokenLanguage == "zh")
        #expect(TakeTranscript(words: [], languageCode: "en").spokenLanguage == "en")
    }
}
