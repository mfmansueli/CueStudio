//
//  AppleLanguageCapabilityCheckerTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What Settings › Language & Region tells for Apple Intelligence, item by item: a lookup Private Cloud Compute couldn't answer (offline) is not
/// a language it refuses, so the item is not shown as one Apple Intelligence can't draft in.
@Suite("Apple language capability checker")
struct AppleLanguageCapabilityCheckerTests {
    private func checker(_ ai: FakeAIModelCapabilities) -> AppleLanguageCapabilityChecker {
        AppleLanguageCapabilityChecker(ai: ai, localizations: ["en", "en-GB", "pt", "pt-PT", "es", "es-419", "fr", "fr-CA"])
    }

    @Test func anUnansweredCloudLookupIsNotShownAsUnsupported() async {
        let unanswered = FakeAIModelCapabilities(cloud: .available, deviceLocales: ["en-US"], cloudUnknown: true)
        #expect(await checker(unanswered).support(.aiWriting, for: .englishUK) == .supported)
        let refused = FakeAIModelCapabilities(cloud: .available, deviceLocales: ["en-US"], cloudLocales: ["en-US"])
        #expect(await checker(refused).support(.aiWriting, for: .englishUK) == .unavailable(.languageNotSupported))
        let written = FakeAIModelCapabilities(cloud: .available, deviceLocales: ["en-US"], cloudLocales: ["en-GB"])
        #expect(await checker(written).support(.aiWriting, for: .englishUK) == .supported)
    }

    /// Each variant is asked as itself: es-MX is not answered by es-ES.
    @Test func eachVariantIsAskedAsItself() async {
        let spain = FakeAIModelCapabilities(deviceLocales: ["es-ES"])
        #expect(await checker(spain).support(.aiWriting, for: .spanish) == .supported)
        #expect(await checker(spain).support(.aiWriting, for: .spanishMexico) == .unavailable(.languageNotSupported))
    }

    /// Every regional variant has its own interface translation.
    @Test(arguments: [CueLanguage.englishUK, .spanishMexico, .portuguesePortugal, .frenchCanada])
    func aVariantsInterfaceIsItsOwn(_ language: CueLanguage) async {
        #expect(await checker(FakeAIModelCapabilities()).support(.interface, for: language) == .supported)
        let without = AppleLanguageCapabilityChecker(ai: FakeAIModelCapabilities(), localizations: ["en", "pt", "es", "fr"])
        #expect(await without.support(.interface, for: language) == .unavailable(.languageNotSupported))
    }
}
