//
//  ScriptRequestFactoryTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// How an idea becomes a request: the platform, the length, the voice, the format and the language.
@MainActor
@Suite("Script request factory")
struct ScriptRequestFactoryTests {
    private func makeFactory(
        scriptLanguage: CueLanguage? = nil, voiceSetUp: Bool = true, defaults: TestDefaults
    ) -> (ScriptRequestFactory, CreatorProfileService) {
        let profile = CreatorProfileService(defaults: defaults.defaults)
        profile.profile.phrases.append("Hey fam")
        if voiceSetUp { profile.saveVoiceSetup(niches: [.tech], vocabulary: .simple, sounds: [.casual]) }
        let factory = ScriptRequestFactory(
            profile: profile, scriptLanguage: scriptLanguage, interfaceLanguage: .english
        )
        return (factory, profile)
    }

    @Test func theIdeaIsTheVideoAndTheVoiceComesAlong() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (factory, _) = makeFactory(defaults: defaults)
        let request = factory.request(idea: "  Why I quit coffee  ", platform: .reels, format: nil)
        #expect(request.source == .prompt("Why I quit coffee"))
        #expect(request.platform == .reels)
        #expect(request.voice?.phrases == ["Hey fam"])
        #expect(request.type == nil)
    }

    @Test func withoutAChosenPlatformItIsTheCreatorsDefault() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (factory, profile) = makeFactory(defaults: defaults)
        #expect(factory.request(idea: "x", platform: nil, format: nil).platform == profile.profile.defaultPlatform)
        profile.profile.defaultPlatform = .stories
        // Whichever it is (Stories too): the creator's default, the same one a blank script gets.
        #expect(factory.defaultPlatform == .stories)
    }

    @Test func theVoiceIsNeverAppliedFromTheDefaultsOfANewProfileOrWhenOff() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let untouched = ScriptRequestFactory(
            profile: CreatorProfileService(defaults: defaults.defaults), scriptLanguage: nil,
            interfaceLanguage: .english
        )
        #expect(untouched.request(idea: "x", platform: nil, format: nil).voice == nil)
        // A catchphrase is an answer, not a default: on its own it already writes in the creator's voice (§11, A5).
        let (onlyAPhrase, _) = makeFactory(voiceSetUp: false, defaults: defaults)
        #expect(onlyAPhrase.request(idea: "x", platform: nil, format: nil).voice?.phrases == ["Hey fam"])
        let (set, profile) = makeFactory(defaults: defaults)
        profile.setWritesInMyVoice(false)
        #expect(set.request(idea: "x", platform: nil, format: nil).voice == nil)
    }

    @Test func aSeriousFormatNeverUsesTheVoiceAndTheFormatRidesInTheRequest() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (factory, _) = makeFactory(defaults: defaults)
        let apology = factory.request(idea: "Last week's video", platform: nil, format: .apology)
        #expect(apology.voice == nil)
        #expect(apology.type == .apology && apology.structure.isSerious)
        let review = factory.request(idea: "A lamp", platform: nil, format: .review)
        #expect(review.voice != nil)
        #expect(review.type == .review)
        #expect(ScriptPromptBuilder.prompt(for: review).contains("review"))
    }

    @Test func twoMinutesAimsForAboutThreeHundredWords() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (factory, _) = makeFactory(defaults: defaults)
        let request = factory.request(idea: "x", platform: .youtube, format: nil, length: .minutes2)
        #expect(request.targetRange == 108...132)
    }

    /// Auto is written to 1:15 to 2:30 (`writingRange`): Ultra all of it, Apple Intelligence its own part of it (`AppleScriptLength.window`).
    @Test func autoLengthReadsThePromptOrFollowsTheWritingRange() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (factory, _) = makeFactory(defaults: defaults)
        let detected = factory.request(idea: "a 30-second video about tea", platform: .tiktok, format: nil)
        #expect(detected.targetRange == 27...33)
        #expect(detected.durationPolicy == .targeted)
        #expect(factory.request(idea: "tea", platform: .shorts, format: nil).durationPolicy == .informative)
        #expect(factory.request(idea: "tea", platform: .shorts, format: nil, length: .minutes2).durationPolicy == .targeted)
        #expect(factory.request(idea: "tea", platform: .shorts, format: nil, engine: .ultra).targetRange == ScriptRequestFactory.writingRange)
        #expect(factory.request(idea: "tea", platform: .shorts, format: nil).targetRange
            == AppleScriptLength.window(within: ScriptRequestFactory.writingRange))
    }

    @Test func theScriptLanguageWinsThenWhatWasTypedThenTheInterface() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (fixed, _) = makeFactory(scriptLanguage: .portugueseBrazil, defaults: defaults)
        #expect(fixed.request(idea: "Why I quit coffee for thirty days", platform: nil, format: nil).language == .portugueseBrazil)
        let (auto, _) = makeFactory(defaults: defaults)
        #expect(auto.request(idea: "Por que eu parei de tomar café por trinta dias", platform: nil, format: nil).language == .portugueseBrazil)
        #expect(auto.request(idea: "Café", platform: nil, format: nil).language == .english)
    }

    // MARK: - Regional variants

    private func makeFactory(
        scriptLanguage: CueLanguage? = nil, interface: CueLanguage? = .english, preferred: [String], defaults: TestDefaults
    ) -> ScriptRequestFactory {
        ScriptRequestFactory(
            profile: CreatorProfileService(defaults: defaults.defaults),
            scriptLanguage: scriptLanguage, interfaceLanguage: interface, preferredLanguages: preferred
        )
    }

    /// An idea read as English on an iPhone set to British English is written in British English.
    @Test func aLanguageReadFromTheIdeaKeepsTheCreatorsOwnVariant() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(preferred: ["en-GB", "it-IT"], defaults: defaults)
        let request = factory.request(idea: "Why I quit coffee for thirty days", platform: nil, format: nil)
        #expect(request.language == .english)
        #expect(request.languageVariant?.identifier(.bcp47) == "en-GB")
        #expect(ScriptPromptBuilder.instructions(for: request).contains("English (United Kingdom)"))
    }

    @Test func europeanPortugueseIsKeptWhenOnlyTheLanguageWasRead() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(preferred: ["pt-PT"], defaults: defaults)
        let request = factory.request(idea: "Por que eu parei de tomar café por trinta dias", platform: nil, format: nil)
        #expect(request.language == .portugueseBrazil)
        #expect(request.languageVariant?.identifier(.bcp47) == "pt-PT")
        #expect(ScriptPromptBuilder.instructions(for: request).contains("Portuguese (Portugal)"))
    }

    /// A language picked in Language & Region is the creator's choice: never refined into a variant they didn't pick.
    @Test func aChosenScriptLanguageIsNeverRefined() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(scriptLanguage: .portugueseBrazil, preferred: ["pt-PT", "en-GB"], defaults: defaults)
        let request = factory.request(idea: "Por que eu parei de tomar café", platform: nil, format: nil)
        #expect(request.language == .portugueseBrazil && request.languageVariant == nil)
        #expect(ScriptPromptBuilder.instructions(for: request).contains("Portuguese (Brazil)"))
        let english = makeFactory(scriptLanguage: .english, preferred: ["en-GB"], defaults: defaults)
        #expect(english.request(idea: "Why I quit coffee for thirty days", platform: nil, format: nil).languageVariant == nil)
    }

    /// The country the iPhone is set to says nothing about who the script is for.
    @Test func noVariantComesFromAnIPhoneWithoutOneInItsLanguages() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(preferred: ["it-IT"], defaults: defaults)
        let request = factory.request(idea: "Why I quit coffee for thirty days", platform: nil, format: nil)
        #expect(request.language == .english && request.languageVariant == nil)
        #expect(ScriptPromptBuilder.languageRule(.english) == "Write the title and every block in English.")
    }

    @Test func theInterfaceLanguageGetsTheCreatorsVariantToo() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(interface: .spanish, preferred: ["es-MX"], defaults: defaults)
        let request = factory.request(idea: "Café", platform: nil, format: nil)
        #expect(request.language == .spanish && request.languageVariant?.identifier(.bcp47) == "es-MX")
    }

    /// A regional interface stands in for the language as Auto-detect does: Spanish, with the iPhone's own Spanish (es-AR), else Mexico's.
    @Test(arguments: [(["es-AR"], "es-AR"), (["es-MX"], "es-MX"), (["en-US"], "es-MX")])
    func aRegionalInterfaceIsWrittenAsOnAutoDetect(preferred: [String], variant: String) {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(interface: .spanishMexico, preferred: preferred, defaults: defaults)
        let request = factory.request(idea: "Café", platform: nil, format: nil)
        #expect(request.language == .spanish)
        #expect(request.languageVariant?.identifier(.bcp47) == variant)
    }

    /// Cue › Language set to pt-PT on an iPhone in English: Portuguese read from the idea (a pt-PT library idea, or typed) is drafted
    /// in pt-PT; the iPhone's own Portuguese still wins when it lists one, and another language read from the idea takes nothing.
    @Test(arguments: [(["en-US"], "pt-PT"), (["en-US", "pt-BR"], "pt-BR"), (["pt"], "pt-PT")])
    func textInTheRegionalInterfacesLanguageTakesItsVariant(preferred: [String], variant: String) {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(interface: .portuguesePortugal, preferred: preferred, defaults: defaults)
        let request = factory.request(idea: "Três erros que te fazem gastar demasiado no supermercado", platform: nil, format: nil)
        #expect(request.language == .portugueseBrazil)
        #expect(request.languageVariant?.identifier(.bcp47) == variant)
        let english = factory.request(idea: "Why I quit coffee for thirty days", platform: nil, format: nil)
        #expect(english.language == .english && english.languageVariant?.identifier(.bcp47) == (preferred.contains("en-US") ? "en-US" : nil))
    }

    /// A variant picked in Language & Region is its own language: named in the instructions, with no variant on top, and the
    /// creator's voice is their Portuguese one (My Cue Voice is per language).
    @Test func aPickedVariantIsItsOwnLanguage() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (portugal, profile) = makeFactory(scriptLanguage: .portuguesePortugal, defaults: defaults)
        let request = portugal.request(idea: "Porque deixei de beber café", platform: nil, format: nil)
        #expect(request.language == .portuguesePortugal && request.languageVariant == nil)
        #expect(ScriptPromptBuilder.instructions(for: request).contains("Write the title and every block in Portuguese (Portugal)."))
        let brazil = ScriptRequestFactory(profile: profile, scriptLanguage: .portugueseBrazil, interfaceLanguage: .english)
        #expect(request.voice == brazil.request(idea: "Porque deixei de beber café", platform: nil, format: nil).voice)
        #expect(request.voice != nil)
    }

    /// British English is English: no "not in English" for it.
    @Test func britishEnglishIsNeverToldItIsNotEnglish() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let (factory, _) = makeFactory(scriptLanguage: .englishUK, defaults: defaults)
        let request = factory.request(idea: "Why I quit coffee for thirty days", platform: nil, format: nil)
        let instructions = ScriptPromptBuilder.instructions(for: request)
        #expect(instructions.contains("Write the title and every block in English (United Kingdom)."))
        #expect(!instructions.contains("not in English"))
        #expect(ScriptPromptBuilder.prompt(for: request).contains("Language of the script: English (United Kingdom)."))
    }

    @Test func aTraditionalIdeaIsWrittenInTraditionalChinese() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let factory = makeFactory(preferred: ["en-US"], defaults: defaults)
        let request = factory.request(idea: "為什麼我三十天不喝咖啡，改變了我的早晨。", platform: nil, format: nil)
        #expect(request.language == .chineseTraditional)
    }
}
