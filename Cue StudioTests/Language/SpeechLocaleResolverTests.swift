//
//  SpeechLocaleResolverTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("SpeechLocaleResolver")
struct SpeechLocaleResolverTests {
    /// An iPhone whose `SpeechTranscriber` has the big languages and whose dictation model has the
    /// rest, like the ones Cue runs on.
    private let device = FakeSpeechLocaleCatalog(
        transcriber: ["en-US", "en-GB", "es-ES", "pt-BR", "fr-FR", "de-DE", "it-IT", "ja-JP", "ko-KR", "zh-CN"],
        dictation: ["en-US", "pt-BR", "pt-PT", "hi-IN", "id-ID", "ar-SA", "tr-TR", "th-TH", "vi-VN", "zh-CN"],
        defaults: ["pt": "pt-PT", "en": "en-US"]
    )

    private func route(_ request: SpeechLanguageRequest, on catalog: FakeSpeechLocaleCatalog? = nil) async -> Result<SpeechRoute, SpeechUnavailableReason> {
        await SpeechLocaleResolver(catalog: catalog ?? device).resolve(request)
    }

    // MARK: - English and Portuguese: the original recognizer, as before

    @Test func englishUsesTheOriginalRecognizer() async throws {
        let route = try await route(.language(.english)).get()
        #expect(route == SpeechRoute(engine: .transcriber, locale: Locale(identifier: "en-US"), language: .english))
    }

    @Test func portugueseUsesTheOriginalRecognizerInBrazilianPortuguese() async throws {
        let route = try await route(.language(.portugueseBrazil)).get()
        #expect(route == SpeechRoute(engine: .transcriber, locale: Locale(identifier: "pt-BR"), language: .portugueseBrazil))
    }

    @Test func anEnglishScriptOnAutoDetectIsHeardAsBefore() async throws {
        let text = "Here are three habits that changed my mornings. First, I drink a glass of water."
        let route = try await route(.detect(text: text, systemLanguages: ["en-US"])).get()
        #expect(route.engine == .transcriber)
        #expect(route.locale.identifier(.bcp47) == "en-US")
    }

    @Test func aPortugueseScriptOnAutoDetectIsHeardInBrazilianPortuguese() async throws {
        let text = "Esses são três hábitos que mudaram as minhas manhãs. Primeiro, eu bebo um copo de água."
        // Cue in English on an Italian iPhone: no Portuguese among the iPhone's languages.
        let route = try await route(.detect(text: text, systemLanguages: ["it-IT", "en-US"])).get()
        #expect(route == SpeechRoute(engine: .transcriber, locale: Locale(identifier: "pt-BR"), language: .portugueseBrazil))
    }

    @Test func aDetectedLanguageKeepsTheCreatorsRegion() async throws {
        let text = "Here are three habits that changed my mornings. First, I drink a glass of water."
        let route = try await route(.detect(text: text, systemLanguages: ["en-GB", "it-IT"])).get()
        #expect(route.locale.identifier(.bcp47) == "en-GB")
    }

    /// An English or Spanish iPhone in a country the recognizer has no model for: the system's own pick changes from one time to the
    /// next, so Voice Following and captions would each download another model. Cue's default is heard, the one a picked language uses.
    @Test func aRegionTheRecognizerLacksIsHeardInCuesDefault() async throws {
        let phone = FakeSpeechLocaleCatalog(
            transcriber: ["en-US", "en-GB", "en-NZ", "es-ES", "es-MX", "es-US", "fr-FR", "fr-BE"],
            defaults: ["en-TR": "en-NZ", "en-001": "en-GB", "en": "en-NZ", "es-TR": "es-US", "es-AR": "es-US", "es-419": "es-US", "fr-TR": "fr-BE"]
        )
        let heard = [
            "en-TR": "en-US", "en-001": "en-US", "en": "en-US", "en-GB": "en-GB", "es-TR": "es-ES", "es-AR": "es-MX", "es-419": "es-MX",
            "es-US": "es-US", "fr-TR": "fr-FR", "fr-BE": "fr-BE",
        ]
        for (system, expected) in heard {
            let route = try await route(.detect(text: "", systemLanguages: [system]), on: phone).get()
            #expect(route.locale.identifier(.bcp47) == expected, "\(system)")
        }
    }

    @Test func theRecognizersOwnPickIsTakenWhenItHasNeitherRegion() async throws {
        let phone = FakeSpeechLocaleCatalog(transcriber: ["en-AU"], defaults: ["en-TR": "en-AU"])
        let route = try await route(.detect(text: "", systemLanguages: ["en-TR"]), on: phone).get()
        #expect(route.locale.identifier(.bcp47) == "en-AU")
    }

    // MARK: - More languages

    @Test func languagesTheOriginalRecognizerLacksUseDictation() async throws {
        for language in [CueLanguage.hindi, .indonesian, .arabic, .turkish, .thai, .vietnamese] {
            let route = try await route(.language(language)).get()
            #expect(route.engine == .dictation)
            #expect(route.locale == language.speechLocale)
            #expect(route.language == language)
        }
    }

    @Test func withoutTheOriginalRecognizerEverythingUsesDictation() async throws {
        let simulator = FakeSpeechLocaleCatalog(dictation: CueLanguage.allCases.map(\.rawValue))
        for language in CueLanguage.allCases {
            let route = try await route(.language(language), on: simulator).get()
            #expect(route.engine == .dictation)
            #expect(route.locale == language.speechLocale)
        }
    }

    // MARK: - Hindi

    /// `SpeechTranscriber` writes Hindi in Latin letters: a script in Devanagari is heard by the
    /// dictation model, which writes Devanagari; a Hinglish script by `SpeechTranscriber`.
    @Test func hindiIsHeardInTheScriptsLetters() async throws {
        let both = FakeSpeechLocaleCatalog(transcriber: ["hi-IN"], dictation: ["hi-IN"])
        let resolver = SpeechLocaleResolver(catalog: both)
        let devanagari = try await resolver.resolve(.language(.hindi), scriptText: "ये तीन आदतें हैं").get()
        #expect(devanagari.engine == .dictation)
        let latin = try await resolver.resolve(.language(.hindi), scriptText: "Ye teen aadatein hain").get()
        #expect(latin.engine == .transcriber)
        let detected = try await resolver.resolve(.detect(text: "ये तीन आदतें हैं जिन्होंने मेरी सुबह बदल दी।", systemLanguages: [])).get()
        #expect(detected.engine == .dictation)
    }

    /// Nothing written yet (a take without a script, an idea dictated into an empty card): heard in Devanagari, Hindi's own letters,
    /// where `SpeechTranscriber` wrote all 15 Hindi takes of a device run in Latin ones.
    @Test func hindiWithNothingWrittenIsHeardInDevanagari() async throws {
        let resolver = SpeechLocaleResolver(catalog: FakeSpeechLocaleCatalog(transcriber: ["hi-IN"], dictation: ["hi-IN"]))
        let empty = try await resolver.resolve(.language(.hindi), scriptText: SpeechLocaleResolver.writing(of: " ", for: .language(.hindi))).get()
        #expect(empty.engine == .dictation)
        // What is written keeps its letters, and Auto-detect and the other languages are heard as before.
        #expect(SpeechLocaleResolver.writing(of: "Ye teen aadatein hain", for: .language(.hindi)) == "Ye teen aadatein hain")
        #expect(SpeechLocaleResolver.writing(of: "", for: .detect(text: "", systemLanguages: ["hi-IN"])).isEmpty)
        for language in CueLanguage.allCases where language != .hindi {
            let letters = SpeechLocaleResolver.writing(of: "", for: .language(language))
            #expect(SpeechLocaleResolver.engines(for: language, scriptText: letters) == [.transcriber, .dictation])
        }
    }

    @Test func otherLanguagesTryTheOriginalRecognizerFirst() {
        for language in CueLanguage.allCases where language != .hindi {
            #expect(SpeechLocaleResolver.engines(for: language, scriptText: "x") == [.transcriber, .dictation])
        }
    }

    // MARK: - Never another language

    @Test func anUnsupportedLanguageIsUnavailableNotReplaced() async {
        let englishOnly = FakeSpeechLocaleCatalog(transcriber: ["en-US"], dictation: ["en-US"])
        let result = await route(.language(.thai), on: englishOnly)
        #expect(result == .failure(.unsupported(.thai)))
    }

    /// A regional variant picked is heard in it alone: missing, it is unavailable, never its language's other variant.
    @Test func aPickedRegionalVariantIsHeardInItOrNotAtAll() async throws {
        let regional = FakeSpeechLocaleCatalog(transcriber: ["en-US", "en-GB", "fr-FR", "fr-CA", "es-ES", "es-MX"], dictation: ["pt-BR", "pt-PT"])
        for language in [CueLanguage.englishUK, .frenchCanada, .spanishMexico, .portuguesePortugal] {
            let route = try await route(.language(language), on: regional).get()
            #expect(route.locale == language.speechLocale && route.language == language, "\(language)")
        }
        let bases = FakeSpeechLocaleCatalog(transcriber: ["en-US", "pt-BR"], dictation: ["en-US", "pt-BR"], defaults: ["pt": "pt-BR", "en": "en-US"])
        #expect(await route(.language(.portuguesePortugal), on: bases) == .failure(.unsupported(.portuguesePortugal)))
        #expect(await route(.language(.englishUK), on: bases) == .failure(.unsupported(.englishUK)))
    }

    /// A recognizer that answers a variant with its language's other one (as dictation answers "pt" with pt-PT) never turns a picked
    /// variant into another: European Portuguese picked is never heard in Brazil's, nor Mexico's Spanish in Spain's.
    @Test func aPickedVariantIsNeverAnsweredWithItsLanguagesOtherVariant() async {
        let stand = FakeSpeechLocaleCatalog(
            transcriber: ["pt-BR", "es-ES", "en-US", "fr-FR"], dictation: ["pt-BR", "es-ES", "en-US", "fr-FR"],
            defaults: ["pt-PT": "pt-BR", "es-MX": "es-ES", "en-GB": "en-US", "fr-CA": "fr-FR"]
        )
        for language in [CueLanguage.portuguesePortugal, .spanishMexico, .englishUK, .frenchCanada] {
            #expect(await route(.language(language), on: stand) == .failure(.unsupported(language)), "\(language)")
        }
        // While Auto-detect, which names the language, takes the default Cue has for it.
        let detected = await route(.detect(text: "", systemLanguages: ["pt-PT"]), on: stand)
        #expect(detected == .success(SpeechRoute(engine: .transcriber, locale: Locale(identifier: "pt-BR"), language: .portugueseBrazil)))
    }

    /// An empty text on Auto-detect reads the iPhone's first language as the language, with its variant first and Cue's default after it.
    @Test func anEmptyTextOnAutoDetectIsTheLanguageWithTheIPhonesVariantFirst() {
        let target = SpeechLocaleResolver.target(for: .detect(text: "", systemLanguages: ["pt-PT", "en-PT"]))
        #expect(target?.language == .portugueseBrazil)
        #expect(target?.candidates.map { $0.identifier(.bcp47) } == ["pt-PT", "pt-BR", "pt"])
    }

    @Test func brazilianPortugueseIsNeverHeardAsEuropeanPortuguese() async {
        let european = FakeSpeechLocaleCatalog(dictation: ["pt-PT"], defaults: ["pt-BR": "pt-PT"])
        let result = await route(.language(.portugueseBrazil), on: european)
        #expect(result == .failure(.unsupported(.portugueseBrazil)))
    }

    @Test func aScriptWithoutWordsHasNoLanguage() async {
        let result = await route(.detect(text: "[pause] 123 — !", systemLanguages: ["en-US"]))
        #expect(result == .failure(.unknownLanguage))
    }

    @Test func aFreestyleTakeListensInTheIPhonesLanguage() async throws {
        let route = try await route(.detect(text: "", systemLanguages: ["pt-BR", "en-US"])).get()
        #expect(route.locale.identifier(.bcp47) == "pt-BR")
    }

    @Test func noRecognitionAtAll() async {
        let result = await route(.language(.english), on: FakeSpeechLocaleCatalog())
        #expect(result == .failure(.noRecognition))
    }

    // MARK: - Chinese: two writing systems

    private let chineseDevice = FakeSpeechLocaleCatalog(
        transcriber: ["zh-CN", "zh-TW", "zh-HK", "en-US"],
        dictation: ["zh-CN", "zh-TW", "zh-HK"],
        defaults: ["zh": "zh-CN"]
    )

    @Test func aTraditionalScriptOnAutoDetectIsHeardInTaiwanChineseNeverSimplified() async throws {
        let text = "這是改變我早晨的三個習慣。第一，我在看手機之前先喝一杯水。"
        let route = try await route(.detect(text: text, systemLanguages: ["en-US"]), on: chineseDevice).get()
        #expect(route.locale.identifier(.bcp47) == "zh-TW")
        #expect(route.language == .chineseTraditional)
    }

    @Test func aSimplifiedScriptOnAutoDetectIsHeardInSimplified() async throws {
        let text = "这是改变我早晨的三个习惯。第一，我在看手机之前先喝一杯水。"
        let route = try await route(.detect(text: text, systemLanguages: ["en-US"]), on: chineseDevice).get()
        #expect(route.locale.identifier(.bcp47) == "zh-CN")
        #expect(route.language == .chineseSimplified)
    }

    @Test func theCreatorsOwnChineseVariantIsKeptInTheScriptsWritingSystem() async throws {
        let text = "這是改變我早晨的三個習慣。第一，我在看手機之前先喝一杯水。"
        // A Simplified-Chinese iPhone doesn't pull Traditional text into Simplified recognition; a Hong Kong one is kept.
        let simplifiedPhone = try await route(.detect(text: text, systemLanguages: ["zh-Hans-CN"]), on: chineseDevice).get()
        #expect(simplifiedPhone.locale.identifier(.bcp47) == "zh-TW")
        let hongKongPhone = try await route(.detect(text: text, systemLanguages: ["zh-Hant-HK"]), on: chineseDevice).get()
        #expect(hongKongPhone.locale.identifier(.bcp47) == "zh-HK")
    }

    @Test func traditionalChineseIsUnavailableNotReplacedBySimplified() async {
        let simplifiedOnly = FakeSpeechLocaleCatalog(transcriber: ["zh-CN"], dictation: ["zh-CN"], defaults: ["zh": "zh-CN", "zh-TW": "zh-CN"])
        let explicit = await route(.language(.chineseTraditional), on: simplifiedOnly)
        #expect(explicit == .failure(.unsupported(.chineseTraditional)))
        let text = "這是改變我早晨的三個習慣。第一，我在看手機之前先喝一杯水。"
        let detected = await route(.detect(text: text, systemLanguages: []), on: simplifiedOnly)
        guard case .failure(.unsupportedDetected) = detected else {
            Issue.record("A Traditional script was heard as Simplified: \(detected)")
            return
        }
    }

    // MARK: - Explicit choices stay as picked

    @Test func anExplicitLanguageIsNotRefinedByTheIPhonesVariant() async throws {
        // The creator picked English; an iPhone in British English doesn't change what was picked (en-US).
        let route = try await route(.language(.english)).get()
        #expect(route.locale.identifier(.bcp47) == "en-US")
    }

    @Test func aDetectedPortugueseKeepsEuropeanPortugueseOnAnEuropeanIPhone() async throws {
        let text = "Estes são três hábitos que mudaram as minhas manhãs. Primeiro, bebo um copo de água antes de pegar no telemóvel."
        let european = FakeSpeechLocaleCatalog(transcriber: ["pt-PT", "pt-BR"], dictation: ["pt-PT", "pt-BR"])
        let route = try await route(.detect(text: text, systemLanguages: ["pt-PT", "en-GB"]), on: european).get()
        #expect(route.locale.identifier(.bcp47) == "pt-PT")
        // While a chosen Brazilian Portuguese never is.
        let chosen = try await self.route(.language(.portugueseBrazil), on: european).get()
        #expect(chosen.locale.identifier(.bcp47) == "pt-BR")
    }
}
