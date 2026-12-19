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
    /// (Cue › Language) is kept. es-419 is Mexico's Spanish (`spanishMexico`), `es` Spain's; pt-PT, en-GB and fr-CA are kept the
    /// same way.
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

    /// An es-419 interface is Mexico's Spanish for the `.lproj`, but Settings names it as iOS does, for every country that runs it, and
    /// its ideas are in Spanish, the language.
    @Test func anES419InterfaceIsNamedForLatinAmerica() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "es-419", systemLanguages: ["es-AR"]))
        #expect(service.interfaceLanguage == .spanishMexico)
        #expect(service.interfaceDisplayName == "Español (Latinoamérica)")
        #expect(service.ideasLanguage == .spanish)
        #expect(LanguageService.displayName(of: .portuguesePortugal, localization: "pt-PT") == "Português (Portugal)")
        #expect(LanguageService.displayName(of: .englishUK, localization: "en-GB") == "English (United Kingdom)")
        #expect(LanguageService.displayName(of: .frenchCanada, localization: "fr-CA") == "Français (Canada)")
        #expect(LanguageService.displayName(of: .portugueseBrazil, localization: "pt") == "Português (Brasil)")
    }

    /// The plain `en`, `es` and `fr` interfaces also run where Cue has no variant (Ireland, Switzerland, Belgium): the App language row
    /// names the language alone, though the pickers name it with its region; a language without a variant keeps the pickers' name.
    @Test func aPlainInterfaceIsNamedForItsLanguage() {
        #expect(LanguageService.displayName(of: .english, localization: "en") == "English")
        #expect(LanguageService.displayName(of: .spanish, localization: "es") == "Español")
        #expect(LanguageService.displayName(of: .french, localization: "fr") == "Français")
        #expect(CueLanguage.english.nativeName == "English (United States)")
        for language in CueLanguage.bases where ![.english, .spanish, .french].contains(language) {
            #expect(LanguageService.displayName(of: language, localization: language.interfaceLocalization) == language.nativeName)
        }
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "fr", systemLanguages: ["fr-CH"]))
        #expect(service.interfaceLanguage == .french)
        #expect(service.interfaceDisplayName == "Français")
    }

    /// A regional variant picked for Voice Following or new scripts is kept as itself after a relaunch.
    @Test func aRegionalVariantSurvivesARelaunch() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let first = makeService(defaults: defaults)
        first.voiceFollowingLanguage = .englishUK
        first.scriptLanguage = .frenchCanada
        let relaunched = makeService(defaults: defaults)
        #expect(relaunched.voiceFollowingLanguage == .englishUK)
        #expect(relaunched.scriptLanguage == .frenchCanada)
        #expect(defaults.defaults.string(forKey: DefaultsKey.scriptLanguage) == "fr-CA")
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
        #expect(traveller.likelySpokenLanguages(for: nil) == [.french, .portugueseBrazil, .englishUK, .spanish])
        #expect(traveller.likelySpokenLanguages(for: TestData.script(text: "Oi, gente!")).isEmpty)
    }

    /// The language picked for a video is likely the next one's too, on an iPhone that doesn't list it: second, never the first, and
    /// kept for the next launch.
    @Test func theLanguageLastPickedForAVideoIsLikelyNext() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let store = InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: ["en-TR"])
        let service = makeService(defaults: defaults, store: store)
        #expect(service.likelySpokenLanguages(for: nil) == [.english])
        service.rememberSpokenLanguage(.turkish)
        #expect(service.likelySpokenLanguages(for: nil) == [.english, .turkish])
        #expect(makeService(defaults: defaults, store: store).likelySpokenLanguages(for: nil) == [.english, .turkish])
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

    /// A picked script language is heard in that variant only: Voice Following in another variant of it is another recognizer, and
    /// captions say so. A script on Auto-detect is its language in any variant, so Voice Following in one of them agrees with it.
    @Test func aRegionalVariantConflictsOnlyWithAScriptPickedInAnotherVariant() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.voiceFollowingLanguage = .spanishMexico
        let text = "Estos son tres hábitos que cambiaron mis mañanas. Primero, bebo un vaso de agua antes de mirar el móvil."
        let spain = TestData.script(text: text, language: .spanish)
        #expect(service.languageConflict(for: spain) == SpeechLanguageConflict(voiceFollowing: .spanishMexico, captions: .spanish))
        #expect(service.languageConflict(for: TestData.script(text: text, language: .spanishMexico)) == nil)
        #expect(service.languageConflict(for: TestData.script(text: text)) == nil)
        service.voiceFollowingLanguage = .english
        #expect(service.languageConflict(for: TestData.script(text: text)) == SpeechLanguageConflict(voiceFollowing: .english, captions: .spanish))
        service.voiceFollowingLanguage = .spanish
        let mexico = TestData.script(text: text, language: .spanishMexico)
        #expect(service.languageConflict(for: mexico) == SpeechLanguageConflict(voiceFollowing: .spanish, captions: .spanishMexico))
    }

    /// An iPhone in en-GB and fr-CA doesn't spend the four languages a take is heard in on two Englishes or two Frenches, and each
    /// is the creator's own variant, first in their list: the take is heard in it. A region Cue has no variant for is the language.
    @Test func aTakesLikelyLanguagesAreEachLanguageOnce() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let store = InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: ["en-GB", "fr-CA", "fr-FR"])
        let service = makeService(defaults: defaults, store: store)
        #expect(service.likelySpokenLanguages(for: nil) == [.englishUK, .frenchCanada])
        func phone(_ localization: String, _ languages: [String]) -> LanguageService {
            makeService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: localization, systemLanguages: languages))
        }
        #expect(phone("pt-PT", ["pt-PT", "pt-BR", "en-AU"]).likelySpokenLanguages(for: nil) == [.portuguesePortugal, .english])
        #expect(phone("pt-BR", ["pt-BR", "pt-PT"]).likelySpokenLanguages(for: nil) == [.portugueseBrazil, .english])
        // The interface's language counts as the language (an es-419 interface doesn't say Mexico).
        #expect(phone("es-419", ["it-IT"]).likelySpokenLanguages(for: nil) == [.italian, .spanish, .english])
        // A picked Script Language is the first, as picked.
        let portugal = phone("pt-PT", ["pt-PT", "en-GB"])
        portugal.scriptLanguage = .portugueseBrazil
        #expect(portugal.likelySpokenLanguages(for: nil) == [.portugueseBrazil, .englishUK])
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

    /// An empty card on a regional interface is heard as on Auto-detect: the iPhone's own variant of the language (es-AR on an
    /// es-419 interface, never Mexico's), else the interface's; the other interfaces in their language, as always.
    @Test(arguments: [
        (CueLanguage.spanishMexico, ["es-AR", "en-US"], SpeechLanguageRequest.detect(text: "", systemLanguages: ["es-AR"])),
        (.spanishMexico, ["en-US", "es-MX"], .detect(text: "", systemLanguages: ["es-MX"])),
        (.spanishMexico, ["en-US"], .detect(text: "", systemLanguages: ["es-MX"])),
        (.portuguesePortugal, ["pt-PT", "en-PT"], .detect(text: "", systemLanguages: ["pt-PT"])),
        (.spanish, ["es-AR"], .language(.spanish)),
        (.italian, ["it-IT"], .language(.italian)),
    ])
    func anEmptyCardIsHeardInTheInterfacesLanguage(interface: CueLanguage, systemLanguages: [String], expected: SpeechLanguageRequest) {
        #expect(LanguageService.interfaceSpeechRequest(interface, systemLanguages: systemLanguages) == expected)
    }

    /// The interface's variant when the iPhone has it, the language's own when it doesn't: never "not available" where Cue
    /// dictated before the variants.
    @Test func aRegionalInterfaceDictatesInItsVariantOrElseInItsLanguage() async throws {
        let request = LanguageService.interfaceSpeechRequest(.portuguesePortugal, systemLanguages: ["pt-PT"])
        let both = FakeSpeechLocaleCatalog(transcriber: ["pt-BR", "pt-PT"])
        let brazilOnly = FakeSpeechLocaleCatalog(transcriber: ["pt-BR"])
        #expect(try await SpeechLocaleResolver(catalog: both).resolve(request).get().locale.identifier(.bcp47) == "pt-PT")
        #expect(try await SpeechLocaleResolver(catalog: brazilOnly).resolve(request).get().locale.identifier(.bcp47) == "pt-BR")
    }

    @Test func anArgentinianOnALatinAmericanInterfaceIsHeardInArgentinianSpanish() async throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "es-419", systemLanguages: ["es-AR"]))
        let catalog = FakeSpeechLocaleCatalog(transcriber: ["es-ES", "es-MX", "es-AR"])
        let route = try await SpeechLocaleResolver(catalog: catalog).resolve(service.dictationRequest(existingText: "")).get()
        #expect(route.locale.identifier(.bcp47) == "es-AR")
        #expect(route.language == .spanish)
    }

    @Test func voiceFollowingsLanguageNeverDecidesWhatAnIdeaIsHeardIn() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.voiceFollowingLanguage = .japanese
        #expect(service.dictationRequest(existingText: "") == .language(.italian))
    }

    // MARK: - Scripts that arrive written

    private static let english = "Here are three habits that changed my mornings. First, I drink a glass of water before I touch my phone. "
        + "Second, I write down one thing I want to finish today."
    private static let portuguese = "Estes são três hábitos que mudaram as minhas manhãs. Primeiro, bebo um copo de água antes de pegar no telemóvel. "
        + "Depois, escrevo uma coisa que quero terminar hoje."

    /// English pasted with the Script Language in Portuguese is read from its text: its captions listen in English.
    @Test func englishPastedWithPortugueseStaysEnglish() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.scriptLanguage = .portugueseBrazil
        let language = service.scriptLanguage(forWritten: Self.english)
        #expect(language == nil)
        let script = Script(title: "", text: Self.english, platform: .tiktok, language: language)
        #expect(SpeechLocaleResolver.target(for: service.captionRequest(for: script))?.language == .english)
    }

    /// Portuguese pasted with Portugal's Portuguese keeps the variant picked.
    @Test func portuguesePastedWithPortugalKeepsPortugal() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.scriptLanguage = .portuguesePortugal
        #expect(service.scriptLanguage(forWritten: Self.portuguese) == .portuguesePortugal)
    }

    /// Too short to tell by, or mostly the Script Language with an English line in it: the Script Language, as before.
    @Test func aShortOrMixedTextKeepsTheScriptLanguage() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        service.scriptLanguage = .portugueseBrazil
        #expect(service.scriptLanguage(forWritten: "Hello and welcome back") == .portugueseBrazil)
        #expect(service.scriptLanguage(forWritten: Self.portuguese + " Let's get started.") == .portugueseBrazil)
    }

    /// On Auto-detect nothing is stamped, whatever the text.
    @Test func autoDetectStampsNothing() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let service = makeService(defaults: defaults)
        #expect(service.scriptLanguage(forWritten: Self.english) == nil)
        #expect(service.scriptLanguage(forWritten: Self.portuguese) == nil)
    }
}
