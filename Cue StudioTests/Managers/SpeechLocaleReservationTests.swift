//
//  SpeechLocaleReservationTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// Which language makes room when the system's five places are taken: one not used since launch, else the one used longest ago,
/// never the one being reserved, whatever order the system lists them in.
@Suite("SpeechLocaleReservation")
struct SpeechLocaleReservationTests {
    /// German was just reserved to compare a take in Portuguese, English, Spanish and German: none of them makes room.
    @Test func aLanguageInUseNeverMakesRoom() {
        let reserved = ["de-DE", "en-US", "es-ES", "fr-FR", "ja-JP"]
        let order = ["de-DE", "pt-BR"]
        #expect(SpeechLocaleReservation.toRelease(from: reserved, making: "pt-BR", usedInOrder: order) == "en-US")
        let later = ["fr-FR", "ja-JP", "de-DE", "pt-BR", "en-US", "es-ES"]
        #expect(SpeechLocaleReservation.toRelease(from: ["de-DE", "en-US", "es-ES", "pt-BR", "zh-CN"], making: "es-ES", usedInOrder: later) == "zh-CN")
    }

    @Test func theLanguageUsedLongestAgoMakesRoom() {
        let order = ["ko-KR", "fr-FR", "de-DE", "en-US", "es-ES", "pt-BR"]
        #expect(SpeechLocaleReservation.toRelease(from: ["de-DE", "en-US", "es-ES", "fr-FR", "ko-KR"], making: "pt-BR", usedInOrder: order) == "ko-KR")
        #expect(SpeechLocaleReservation.toRelease(from: ["pt-BR"], making: "pt-BR", usedInOrder: order) == nil)
    }

    /// Simplified and Traditional Chinese share a model: making room for one never releases the other while another language can.
    @Test func anotherVariantOfTheLanguageIsReleasedLast() {
        let order = ["zh-CN", "hi-IN", "pt-BR", "en-US", "es-ES", "zh-TW"]
        let reserved = ["zh-CN", "es-ES", "pt-BR", "en-US", "hi-IN"]
        #expect(SpeechLocaleReservation.toRelease(from: reserved, making: "zh-TW", usedInOrder: order) == "hi-IN")
        #expect(SpeechLocaleReservation.toRelease(from: ["zh-CN"], making: "zh-TW", usedInOrder: order) == "zh-CN")
    }

    /// Spain's and Mexico's Spanish are two places: switching between them makes room with the oldest other language first, and
    /// releases another Spanish only when every place is Spanish. The same for Portugal's and Brazil's Portuguese.
    @Test func switchingBetweenTwoVariantsReleasesAnotherLanguageFirst() {
        let order = ["es-ES", "de-DE", "en-US", "fr-FR", "pt-BR", "es-MX"]
        let reserved = ["es-ES", "de-DE", "en-US", "fr-FR", "pt-BR"]
        #expect(SpeechLocaleReservation.toRelease(from: reserved, making: "es-MX", usedInOrder: order) == "de-DE")
        let back = ["es-MX", "de-DE", "en-US", "fr-FR", "pt-BR", "es-ES"]
        #expect(SpeechLocaleReservation.toRelease(from: ["es-MX", "de-DE", "en-US", "fr-FR", "pt-BR"], making: "es-ES", usedInOrder: back) == "de-DE")
        // Only Spanish reserved: one not used since launch goes first, else the one used longest ago.
        #expect(SpeechLocaleReservation.toRelease(from: ["es-ES", "es-US"], making: "es-MX", usedInOrder: order) == "es-US")
        #expect(SpeechLocaleReservation.toRelease(from: ["es-ES", "es-MX"], making: "es-ES", usedInOrder: order) == "es-MX")
        let portuguese = ["pt-BR", "ja-JP", "pt-PT"]
        #expect(SpeechLocaleReservation.toRelease(from: ["pt-BR", "ja-JP", "ko-KR", "it-IT", "nl-NL"], making: "pt-PT", usedInOrder: portuguese) == "ko-KR")
    }
}
