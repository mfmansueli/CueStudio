//
//  SiriLanguageMatchTests.swift
//  Cue StudioTests
//

import Foundation
import FoundationModels
import Testing
@testable import Cue_Studio

/// Apple Intelligence runs only when Siri speaks the iPhone's language. FoundationModels reports that as a model not ready (or Apple
/// Intelligence off), so Cue tells it apart: only a different language is told, never a region or a guess.
@Suite("SiriLanguageMatch")
struct SiriLanguageMatchTests {
    @Test func anotherLanguageIsTold() {
        #expect(SiriLanguageMatch.differs(siri: "en-US", iPhone: "pt-BR"))
        #expect(SiriLanguageMatch.differs(siri: "pt-PT", iPhone: "es-419"))
    }

    @Test func theSameLanguageInAnotherRegionOrScriptIsNot() {
        #expect(!SiriLanguageMatch.differs(siri: "pt-BR", iPhone: "pt-BR"))
        #expect(!SiriLanguageMatch.differs(siri: "en-GB", iPhone: "en-US"))
        #expect(!SiriLanguageMatch.differs(siri: "zh-CN", iPhone: "zh-Hans-CN"))
    }

    @Test func nothingKnownIsNothingTold() {
        #expect(!SiriLanguageMatch.differs(siri: nil, iPhone: "pt-BR"))
        #expect(!SiriLanguageMatch.differs(siri: "", iPhone: "pt-BR"))
        #expect(!SiriLanguageMatch.differs(siri: "en-US", iPhone: nil))
    }

    @Test func aModelNotReadyOrTurnedOffIsSirisLanguageWhenTheyDiffer() {
        let notReady = SystemLanguageModel.Availability.unavailable(.modelNotReady)
        let off = SystemLanguageModel.Availability.unavailable(.appleIntelligenceNotEnabled)
        #expect(AppleAIModelCapabilities.status(notReady) { true } == .siriLanguageDiffers)
        #expect(AppleAIModelCapabilities.status(notReady) { false } == .preparing)
        #expect(AppleAIModelCapabilities.status(off) { true } == .siriLanguageDiffers)
        #expect(AppleAIModelCapabilities.status(off) { false } == .turnedOff)
        // A device that can't run it, or one that runs it, says so whatever Siri speaks.
        #expect(AppleAIModelCapabilities.status(.unavailable(.deviceNotEligible)) { true } == .deviceNotEligible)
        #expect(AppleAIModelCapabilities.status(.available) { true } == .available)
    }

    /// Cue in Portuguese on an English iPhone: Cue's own list starts with Portuguese, and Siri in English is no mismatch.
    @Test func theIPhonesLanguageIsTheOneAfterCuesOwnChoice() {
        #expect(SystemAppLanguageStore.systemLanguages(override: ["pt-BR", "en-US", "fr-FR"]) == ["en-US", "fr-FR"])
        #expect(SystemAppLanguageStore.systemLanguages(override: nil) == Locale.preferredLanguages)
    }
}
