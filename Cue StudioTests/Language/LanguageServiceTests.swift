//
//  LanguageServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The three languages stay apart: none changes another, and each survives a relaunch.
@MainActor
@Suite("LanguageService")
struct LanguageServiceTests {
    private func makeService(
        defaults: TestDefaults, store: InMemoryAppLanguageStore = InMemoryAppLanguageStore(systemLocalization: "it", systemLanguages: ["it-IT"])
    ) -> LanguageService {
        LanguageService(defaults: defaults.defaults, store: store)
    }

    /// The app language picked in the iPhone's Settings (Cue › Language), on an iPhone in Italian.
    private func makeService(defaults: TestDefaults, appLanguage: String) -> LanguageService {
        makeService(defaults: defaults, store: InMemoryAppLanguageStore(chosenLocalization: appLanguage, systemLocalization: "it", systemLanguages: ["it-IT"]))
    }

    @Test func followsTheIPhoneUntilALanguageIsPicked() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        #expect(service.appLanguage == nil)
        #expect(service.interfaceLanguage == .italian)
        #expect(service.voiceFollowingLanguage == nil)
        #expect(service.scriptLanguage == nil)
    }

    @Test func anIPhoneLanguageCueDoesntHaveShowsEnglish() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "ru", systemLanguages: ["ru-RU"]))
        #expect(service.interfaceLanguage == .english)
    }

    /// The core case: iPhone in Italian, Cue in English, a Portuguese script read in Portuguese.
    @Test func italianIPhoneEnglishCuePortugueseScriptAndVoice() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let store = InMemoryAppLanguageStore(chosenLocalization: "en", systemLocalization: "it", systemLanguages: ["it-IT"])
        let service = makeService(defaults: defaults, store: store)
        service.scriptLanguage = .portugueseBrazil
        service.voiceFollowingLanguage = .portugueseBrazil
        #expect(service.interfaceLanguage == .english)
        #expect(store.chosenLocalization == "en")
        #expect(store.systemLanguages == ["it-IT"])
        let script = TestData.script(text: "Oi, gente!", language: .portugueseBrazil)
        #expect(service.speechRequest(for: script) == .language(.portugueseBrazil))
    }

    @Test func changingVoiceFollowingChangesNothingElse() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, appLanguage: "en")
        service.scriptLanguage = .portugueseBrazil
        service.voiceFollowingLanguage = .english
        #expect(service.interfaceLanguage == .english)
        #expect(service.appLanguage == .english)
        #expect(service.scriptLanguage == .portugueseBrazil)
    }

    @Test func changingTheScriptLanguageChangesNothingElse() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, appLanguage: "it")
        service.voiceFollowingLanguage = .english
        service.scriptLanguage = .japanese
        #expect(service.interfaceLanguage == .italian)
        #expect(service.voiceFollowingLanguage == .english)
    }

    @Test func everyLanguageSurvivesARelaunch() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let store = InMemoryAppLanguageStore(chosenLocalization: "en", systemLocalization: "it", systemLanguages: ["it-IT"])
        let first = makeService(defaults: defaults, store: store)
        first.voiceFollowingLanguage = .portugueseBrazil
        first.scriptLanguage = .spanish
        let relaunched = makeService(defaults: defaults, store: store)
        #expect(relaunched.appLanguage == .english)
        #expect(relaunched.interfaceLanguage == .english)
        #expect(relaunched.voiceFollowingLanguage == .portugueseBrazil)
        #expect(relaunched.scriptLanguage == .spanish)
    }

    @Test func theInterfaceIsAppliedOnceAtLaunch() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        var applied: [CueLanguage] = []
        var localizations: [String] = []
        _ = LanguageService(
            defaults: defaults.defaults,
            store: InMemoryAppLanguageStore(chosenLocalization: "ar", systemLocalization: "en", systemLanguages: ["en-US"]),
            apply: { language, localization in
                applied.append(language)
                localizations.append(localization)
            }
        )
        #expect(applied == [.arabic])
        #expect(localizations == ["ar"])
    }

    /// Latin American Spanish is a regional variant of the interface (es-419: Agregar, Configuración…): an iPhone in Spanish
    /// from Mexico, Argentina or the US gets it, one in Spanish from Spain gets `es`, and a pick in the iPhone's Settings
    /// (Cue › Language) is kept. Either way the interface language is Spanish. pt-PT, en-GB and fr-CA are kept the same way.
    @Test(arguments: [
        (nil, "es-419", "es-419"), (nil, "es", "es"), ("es-419", "en", "es-419"), ("es", "es-419", "es"), (nil, "en", "en"),
        ("pt", "es-419", "pt"), (nil, "pt-PT", "pt-PT"), (nil, "en-GB", "en-GB"), (nil, "fr-CA", "fr-CA"), ("pt-PT", "en", "pt-PT"),
        ("pt", "pt-PT", "pt"),
    ] as [(String?, String, String)])
    func aRegionalVariantOfTheInterfaceIsKept(chosen: String?, system: String, expected: String) {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        var applied: [String] = []
        let service = LanguageService(
            defaults: defaults.defaults,
            store: InMemoryAppLanguageStore(chosenLocalization: chosen, systemLocalization: system, systemLanguages: ["es-MX"]),
            apply: { _, localization in applied.append(localization) }
        )
        #expect(service.interfaceLocalization == expected)
        #expect(applied == [expected])
        #expect(service.interfaceLanguage == CueLanguage.matching(interfaceLocalization: expected))
    }

    /// The app language is never what Voice Following listens for.
    @Test func voiceFollowingNeverUsesTheAppLanguage() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, appLanguage: "ja")
        let script = TestData.script(text: "Here are three habits that changed my mornings.")
        #expect(service.speechRequest(for: script) == .detect(text: script.text, systemLanguages: ["it-IT"]))
    }

    // MARK: - Captions and Clean Up

    /// Captions hear a take in the script's language, whatever Voice Following listens in.
    @Test func captionsListenInTheScriptsLanguage() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, appLanguage: "en")
        service.voiceFollowingLanguage = .english
        let script = TestData.script(text: "Oi, gente!", language: .portugueseBrazil)
        #expect(service.speechRequest(for: script) == .language(.english))
        #expect(service.captionRequest(for: script) == .language(.portugueseBrazil))
    }

    /// A script on Auto-detect is read from its text, as it always was.
    @Test func captionsOfAnAutoDetectScriptReadItsText() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.voiceFollowingLanguage = .japanese
        let script = TestData.script(text: "Here are three habits that changed my mornings.")
        #expect(service.captionRequest(for: script) == .detect(text: script.text, systemLanguages: ["it-IT"]))
    }

    /// A take without a script: the language new scripts start in, else the iPhone's.
    @Test func captionsOfAFreestyleTakeUseTheScriptLanguage() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.voiceFollowingLanguage = .english
        #expect(service.captionRequest(for: nil) == .detect(text: "", systemLanguages: ["it-IT"]))
        service.scriptLanguage = .spanish
        #expect(service.captionRequest(for: nil) == .language(.spanish))
    }

    /// A take without a script is compared in the languages it's likely spoken in, the one it would be heard in first; one with a
    /// script never is (it was read in the script's language).
    @Test func aTakeWithoutAScriptIsComparedInItsLikelyLanguages() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        #expect(service.likelySpokenLanguages(for: nil) == [.italian, .english])
        let traveller = makeService(
            defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "pt-BR", systemLanguages: ["pt-BR", "en-GB", "es-ES"])
        )
        traveller.scriptLanguage = .french
        #expect(traveller.likelySpokenLanguages(for: nil) == [.french, .portugueseBrazil, .english, .spanish])
        #expect(traveller.likelySpokenLanguages(for: TestData.script(text: "Oi, gente!")).isEmpty)
    }

    /// Voice Following and captions never disagree silently.
    @Test func aDifferentVoiceFollowingLanguageIsAConflict() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        let portuguese = TestData.script(text: "Esses são três hábitos que mudaram as minhas manhãs.")
        #expect(service.languageConflict(for: portuguese) == nil)
        service.voiceFollowingLanguage = .portugueseBrazil
        #expect(service.languageConflict(for: portuguese) == nil)
        service.voiceFollowingLanguage = .english
        let conflict = service.languageConflict(for: portuguese)
        #expect(conflict == SpeechLanguageConflict(voiceFollowing: .english, captions: .portugueseBrazil))
        #expect(conflict?.message.contains(CueLanguage.portugueseBrazil.localizedName) == true)
        #expect(service.languageConflict(for: nil) == nil)
    }

    // MARK: - Dictation

    @Test func anIdeaIsHeardInTheScriptLanguageWhenOneIsSet() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.scriptLanguage = .portugueseBrazil
        // Even over a typed English idea: the script is what gets written in it.
        #expect(service.dictationRequest(existingText: "A video about my morning coffee") == .language(.portugueseBrazil))
        #expect(service.dictationRequest(existingText: "") == .language(.portugueseBrazil))
    }

    @Test func withoutAScriptLanguageTheTypedIdeaDecidesAndTheInterfaceIsTheFallback() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        // Nothing typed: the interface's language (Italian here), as the generated script would be.
        #expect(service.dictationRequest(existingText: "") == .language(.italian))
        #expect(service.dictationRequest(existingText: "  ") == .language(.italian))
        // Too little to tell a language from.
        #expect(service.dictationRequest(existingText: "café") == .language(.italian))
        // Enough typed: its language, whatever the interface is.
        let typed = "Esses são três hábitos que mudaram as minhas manhãs"
        #expect(service.dictationRequest(existingText: typed) == .detect(text: typed, systemLanguages: ["it-IT"]))
    }

    /// A language read from the typed idea keeps the creator's own regional variant (en-GB over en-US),
    /// the way captions and Voice Following already did: it goes through the same detection.
    @Test func aDetectedIdeaKeepsTheCreatorsRegionalVariant() async throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let store = InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: ["en-GB", "it-IT"])
        let service = makeService(defaults: defaults, store: store)
        let typed = "Here are three habits that changed my mornings"
        let request = service.dictationRequest(existingText: typed)
        #expect(request == .detect(text: typed, systemLanguages: ["en-GB", "it-IT"]))
        let catalog = FakeSpeechLocaleCatalog(transcriber: ["en-US", "en-GB"], dictation: ["en-US"])
        let route = try await SpeechLocaleResolver(catalog: catalog).resolve(request).get()
        #expect(route.locale.identifier(.bcp47) == "en-GB")
    }

    @Test func aChosenScriptLanguageIsNeverRefinedByTheIPhonesVariant() async throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let store = InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: ["en-GB"])
        let service = makeService(defaults: defaults, store: store)
        service.scriptLanguage = .english
        #expect(service.dictationRequest(existingText: "Here are three habits that changed my mornings") == .language(.english))
        let catalog = FakeSpeechLocaleCatalog(transcriber: ["en-US", "en-GB"])
        let route = try await SpeechLocaleResolver(catalog: catalog).resolve(.language(.english)).get()
        #expect(route.locale.identifier(.bcp47) == "en-US")
    }

    @Test func voiceFollowingsLanguageNeverDecidesWhatAnIdeaIsHeardIn() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.voiceFollowingLanguage = .japanese
        #expect(service.dictationRequest(existingText: "") == .language(.italian))
    }
}
