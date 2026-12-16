//
//  SpokenLanguageDeviceTests.swift
//  Cue StudioTests
//

import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// Which language a take without a script is spoken in, on this device's own recognizers: each recording of the run's voice
/// (`SpeechSample`: Apple's system voice, or four people reading FLEURS sentences) is compared among the languages an iPhone
/// in Portuguese would try (Portuguese, English, Spanish) and its own, starting from a wrong one, and has to be found. A
/// language this device can't hear is *not validated*, never passed. Opt-in, like `CaptionSpeechTests`
/// (`TEST_RUNNER_CUE_SPEECH_E2E=1`).
@Suite(
    "Spoken language on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
struct SpokenLanguageDeviceTests {
    @Test(arguments: CueLanguage.allCases)
    func theLanguageSpokenIsFound(language: CueLanguage) async throws {
        await KeepScreenAwake.enable()
        guard case .success(let route) = await SpeechLocaleResolver().resolve(.language(language)) else {
            try Test.cancel("\(language.rawValue) not validated: this device has no recognizer for it")
        }
        // Start from a language that isn't the one spoken, as a take without a script on an iPhone in another language would.
        let first: CueLanguage = language.base == .portugueseBrazil ? .english : .portugueseBrazil
        // One candidate a language, in the iPhone's own variant of it, as `LanguageService.likelySpokenLanguages` lists them: an
        // iPhone set to en-GB compares English as en-GB, never en-US against en-GB (two readings of one language, an accent apart,
        // that the recognizers' confidence can't tell; measured 21/11: pt-PT's readings tied with pt-BR's and the first one kept them).
        var candidates = [first, .portugueseBrazil, .english, .spanish, language].map { $0.base == language.base ? language : $0 }
        var seen = Set<CueLanguage>()
        candidates = candidates.filter { seen.insert($0.base).inserted }
        // The language spoken is on this device, as on an iPhone set to it (its place taken as the identifier takes the
        // candidates', so taking it never releases one of them).
        let modules: [any SpeechModule] = route.engine == .transcriber
            ? [SpeechTranscriber(locale: route.locale, preset: .transcription)]
            : [DictationTranscriber(locale: route.locale, preset: .shortDictation)]
        SpeechLocaleReservation.willUse(candidates.map(\.locale))
        await SpeechLocaleReservation.reserve(route.locale)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) { try await request.downloadAndInstall() }
        for sample in try SpeechSample.samples(of: language) {
            let started = ContinuousClock.now
            let found = try await SpokenLanguageIdentifier(listener: ReportingLanguageListener()).finding(in: sample.url, among: candidates)
            let took = (ContinuousClock.now - started) / .seconds(1)
            print(
                "SPOKEN \(language.rawValue) \(sample.label): found \(found) among \(candidates.map(\.rawValue))"
                    + " in \(String(format: "%.1f", took)) s"
            )
            #expect(found == .spoken(language), "\(sample.label): \(found)")
        }
    }
}
