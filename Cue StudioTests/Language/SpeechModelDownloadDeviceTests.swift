//
//  SpeechModelDownloadDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// A speech model's first download on this device, as a new iPhone has it: Voice Following and captions asking for the same model at
/// once (a first video recorded seconds after the first flight), a download stopped halfway, and listening while another part of the
/// app still downloads. In languages Cue doesn't have, whose models no other test put here; each case takes one and needs it absent
/// (else it says so). Opt-in (`TEST_RUNNER_CUE_SPEECH_E2E=1`; `TEST_RUNNER_CUE_MODELS=ru-RU,pl-PL,uk-UA`).
@Suite(
    "A speech model's first download on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
struct SpeechModelDownloadDeviceTests {
    private static let locales = (ProcessInfo.processInfo.environment["CUE_MODELS"] ?? "ru-RU,pl-PL,uk-UA").split(separator: ",").map(String.init)

    private func module(_ code: String) -> DictationTranscriber {
        DictationTranscriber(
            locale: Locale(identifier: code), contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange]
        )
    }

    private func install(_ code: String, as name: String, started: ContinuousClock.Instant) async -> Result<Bool, any Error> {
        func at() -> String { String(format: "%.1f s", (ContinuousClock.now - started) / .seconds(1)) }
        do {
            print("MODEL \(code) \(name) asks at \(at()) · status \(await AssetInventory.status(forModules: [module(code)]))")
            let there = try await SpeechModelInstaller.install(module(code), progress: { _ in })
            print("MODEL \(code) \(name) ready at \(at()) · status \(await AssetInventory.status(forModules: [module(code)]))")
            return .success(there)
        } catch {
            print("MODEL \(code) \(name) FAILED at \(at()) · \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)")
            return .failure(error)
        }
    }

    private func listen(_ code: String, as name: String) async throws {
        let heard = module(code)
        let collector = Task {
            var text = ""
            for try await result in heard.results { text += String(result.text.characters) }
            return text
        }
        do {
            let analyzer = SpeechAnalyzer(modules: [heard])
            let clip = try #require(try SpokenLanguageIdentifier.clip(of: TestBundle.url("speech-en-US", "m4a")))
            if let last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: clip)) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            print("MODEL \(code) \(name) listened: \(try await collector.value.count) letters")
        } catch {
            collector.cancel()
            print("MODEL \(code) \(name) couldn't listen · \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)")
            throw error
        }
    }

    /// Voice Following and captions ask for the same model half a second apart: both get it, and captions can listen.
    @Test func twoPartsOfCueAskForTheSameModel() async throws {
        await KeepScreenAwake.enable()
        let code = Self.locales[0]
        let locale = Locale(identifier: code)
        let places = await AssetInventory.reservedLocales.map { $0.identifier(.bcp47) }
        print("MODEL \(code) before: \(await AssetInventory.status(forModules: [module(code)])) · places \(places)")
        await SpeechLocaleReservation.reserve(locale)
        let started = ContinuousClock.now
        async let first = install(code, as: "first", started: started)
        try await Task.sleep(for: .seconds(0.5))
        async let second = install(code, as: "second", started: started)
        let results = await [first, second]
        try await listen(code, as: "after both")
        #expect(results.allSatisfy { (try? $0.get()) == true })
        await AssetInventory.release(reservedLocale: locale)
    }

    /// Stop, then Generate captions again.
    @Test func aDownloadStoppedHalfwayGoesOnWhenAskedAgain() async throws {
        let code = Self.locales[1]
        let locale = Locale(identifier: code)
        print("MODEL \(code) before: \(await AssetInventory.status(forModules: [module(code)]))")
        await SpeechLocaleReservation.reserve(locale)
        let started = ContinuousClock.now
        let stopped = Task { await install(code, as: "stopped", started: started) }
        try await Task.sleep(for: .seconds(0.7))
        stopped.cancel()
        _ = await stopped.value
        let again = await install(code, as: "again", started: started)
        try await listen(code, as: "after asking again")
        #expect((try? again.get()) == true)
        await AssetInventory.release(reservedLocale: locale)
    }

    /// A language that had a place and lost it (five places in all) is asked for again.
    @Test func aModelWhoseLanguageLostItsPlaceIsStillHeard() async throws {
        let code = Self.locales[2]
        let locale = Locale(identifier: code)
        print("MODEL \(code) before: \(await AssetInventory.status(forModules: [module(code)]))")
        await SpeechLocaleReservation.reserve(locale)
        let started = ContinuousClock.now
        _ = await install(code, as: "with a place", started: started)
        await AssetInventory.release(reservedLocale: locale)
        print("MODEL \(code) without its place: \(await AssetInventory.status(forModules: [module(code)]))")
        let again = await install(code, as: "without a place", started: started)
        try? await listen(code, as: "without a place")
        #expect((try? again.get()) == true)
        await AssetInventory.release(reservedLocale: locale)
    }
}
