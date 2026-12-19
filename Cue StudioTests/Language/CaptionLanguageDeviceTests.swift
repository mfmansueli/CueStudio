//
//  CaptionLanguageDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// Captions the way a creator asks for them, on this device: a video of each recording of the run's voice (`SpeechSample`) goes
/// through `TakeEditService.captions`, in the language `LanguageService` works out from the iPhone's languages, the Script
/// Language and the script. `CaptionSpeechTests` says how well a language is heard once it is chosen; this says whether the
/// right one is chosen. Every case is reported, and has to come back in the language spoken or ask for it (the captions panel asking
/// is the designed answer when Cue isn't sure, LOCALIZATION §5): only captions kept in another language, unasked, fail. A script whose
/// language the creator picked (`scriptSaysEnglish`) is heard in that language, as the creator asked (16/12): it has to show the
/// script's words, and the language heard is reported. A language this device can't run is *not validated*, never passed. Opt-in,
/// like `CaptionSpeechTests` (`TEST_RUNNER_CUE_SPEECH_E2E=1`, `_LANGUAGES`, `_VOICE`).
@Suite(
    "Language captions are heard in on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
@MainActor
struct CaptionLanguageDeviceTests {
    /// How the creator's iPhone and Cue are set, and what the take has.
    enum Setting: String, CaseIterable, Sendable {
        /// The iPhone and Cue in the language spoken, no script.
        case iPhoneInIt
        /// The iPhone in English with the language spoken second on its list, no script.
        case iPhoneListsIt
        /// The iPhone in English and nothing else, no script.
        case iPhoneInEnglish
        /// The iPhone in the language spoken, Language & Region's Script Language in English, no script.
        case scriptLanguageInEnglish
        /// The iPhone in English, a script in the language spoken on Auto-detect.
        case scriptOnAuto
        /// The iPhone in English, a script in the language spoken that the creator set to English: their pick wins.
        case scriptSaysEnglish
    }

    /// The other way around: an iPhone and Cue in `phone`, and a take without a script spoken in English.
    @Test(arguments: CueLanguage.bases.filter { $0 != .english })
    func englishIsHeardOnAnIPhoneInAnotherLanguage(phone: CueLanguage) async throws {
        guard SpeechSample.isPlayed(phone) else { return }
        KeepScreenAwake.enable()
        guard case .success(let route) = await SpeechLocaleResolver().resolve(.language(phone)) else {
            try Test.cancel("\(phone.rawValue) not validated: this device has no recognizer for it")
        }
        print("CAPTION LANGUAGE iPhone in \(phone.rawValue): \(route.engine) · model \(await AppleSpeechLocaleCatalog().assetStatus(of: route))")
        for sample in try SpeechSample.human().filter({ $0.language == .english }).prefix(2) {
            let take = try await Self.take(speaking: sample.url)
            defer { try? FileManager.default.removeItem(at: take) }
            let defaults = try #require(UserDefaults(suiteName: "caption-language-\(UUID().uuidString)"))
            let store = InMemoryAppLanguageStore(systemLocalization: phone.interfaceLocalization, systemLanguages: [phone.rawValue, "en-US"])
            try await caption(
                take, of: sample, script: nil, languages: LanguageService(defaults: defaults, store: store), as: "iPhone in \(phone.rawValue)"
            )
        }
    }

    @Test(arguments: CueLanguage.bases)
    func captionsComeInTheLanguageSpoken(language: CueLanguage) async throws {
        KeepScreenAwake.enable()
        let samples = try SpeechSample.samples(of: language)
        guard !samples.isEmpty else { return }
        let resolved = await SpeechLocaleResolver().resolve(.language(language))
        guard case .success(let route) = resolved else {
            try Test.cancel("\(language.rawValue) not validated: this device has no recognizer for it")
        }
        print("CAPTION LANGUAGE \(language.rawValue): \(route.engine) · \(route.locale.identifier(.bcp47)) · model \(await AppleSpeechLocaleCatalog().assetStatus(of: route))")
        for sample in samples {
            let take = try await Self.take(speaking: sample.url)
            defer { try? FileManager.default.removeItem(at: take) }
            for setting in Setting.allCases {
                let defaults = try #require(UserDefaults(suiteName: "caption-language-\(UUID().uuidString)"))
                let script: Script? = switch setting {
                case .scriptOnAuto: Script(title: "", text: sample.script, platform: .tiktok)
                case .scriptSaysEnglish: Script(title: "", text: sample.script, platform: .tiktok, language: .english)
                default: nil
                }
                let languages = Self.languages(for: setting, spoken: language, defaults: defaults)
                try await caption(take, of: sample, script: script, languages: languages, as: setting.rawValue)
            }
        }
    }

    private func caption(_ take: URL, of sample: SpeechSample, script: Script?, languages: LanguageService, as setting: String) async throws {
        let started = ContinuousClock.now
        let outcome: CaptionOutcome
        do {
            let service = TakeEditService(
                sounds: RecordingSoundCache(), spokenLanguages: SpokenLanguageIdentifier(listener: ReportingLanguageListener()), myWords: FakeMyWordsStore()
            )
            outcome = try await service.captions(
                forVideoAt: take, script: script?.text ?? "", language: languages.captionRequest(for: script),
                spokenAmong: languages.likelySpokenLanguages(for: script), progress: { _ in }
            )
        } catch {
            print("CAPTION LANGUAGE \(sample.label) \(setting): FAILED · \(error)")
            Issue.record("\(sample.label) \(setting): \(error)")
            return
        }
        let took = String(format: "%.1f", (ContinuousClock.now - started) / .seconds(1))
        if case .unavailable(.unknownLanguage) = outcome {
            print("CAPTION LANGUAGE \(sample.label) \(setting): ASKS · \(took) s")
            return
        }
        guard case .captions(let lines, let transcript) = outcome else {
            print("CAPTION LANGUAGE \(sample.label) \(setting): NO CAPTIONS · \(outcome) · \(took) s")
            Issue.record("\(sample.label) \(setting): \(outcome)")
            return
        }
        let heard = CueLanguage.matching(languageCode: transcript.languageCode)
        let shown = lines.map(\.text).joined(separator: " ")
        guard let script, let picked = script.language else {
            print(
                "CAPTION LANGUAGE \(sample.label) \(setting): heard in \(transcript.languageCode) · \(transcript.words.count) words · \(took) s"
                    + " · “\(lines.map(\.text).joined(separator: " | ").prefix(200))”"
            )
            #expect(heard?.base == sample.language.base, "\(sample.label) \(setting): heard in \(transcript.languageCode)")
            return
        }
        // A language the creator picked on the script always wins (DESIGN_PROJECT §41, 16/12): the captions are heard in it and
        // carry the script's own words. The language heard is reported, not judged.
        let share = Self.share(of: script.text, in: shown, language: sample.language)
        print(
            "CAPTION LANGUAGE \(sample.label) \(setting): creator's pick \(picked.rawValue) · heard in \(transcript.languageCode)"
                + " · \(Int((share * 100).rounded()))% of the script's words · \(took) s"
        )
        #expect(share >= Self.scriptWordsShown, "\(sample.label) \(setting): \(Int((share * 100).rounded()))% of the script's words")
    }

    /// Of the script's words, how many a creator's pick must show at least: the script's words, with a sentence the recognizer
    /// made up of its own (a Portuguese sentence heard by English's) still under half.
    private static let scriptWordsShown = 0.5

    /// The share of `script`'s words that `shown` has, each word counted once, compared without case or punctuation.
    private static func share(of script: String, in shown: String, language: CueLanguage) -> Double {
        func words(_ text: String) -> [String] {
            CaptionText.words(in: text, language: language)
                .map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }
                .filter { !$0.isEmpty }
        }
        let expected = Set(words(script))
        guard !expected.isEmpty else { return 0 }
        return Double(expected.intersection(words(shown)).count) / Double(expected.count)
    }

    private static func languages(for setting: Setting, spoken: CueLanguage, defaults: UserDefaults) -> LanguageService {
        let store: InMemoryAppLanguageStore = switch setting {
        case .iPhoneInIt, .scriptLanguageInEnglish:
            InMemoryAppLanguageStore(systemLocalization: spoken.interfaceLocalization, systemLanguages: [spoken.rawValue])
        case .iPhoneListsIt: InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: ["en-US", spoken.rawValue])
        case .iPhoneInEnglish, .scriptOnAuto, .scriptSaysEnglish: InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: ["en-US"])
        }
        let service = LanguageService(defaults: defaults, store: store)
        if setting == .scriptLanguageInEnglish { service.scriptLanguage = .english }
        return service
    }

    /// A video that shows plain frames and plays `speech` as its sound.
    private static func take(speaking speech: URL) async throws -> URL {
        let sound = AVURLAsset(url: speech)
        let length = try await sound.load(.duration)
        let frames = try await TestFootage.make(seconds: Int(length.seconds.rounded(.up)), width: 720, height: 1280)
        defer { try? FileManager.default.removeItem(at: frames) }
        // Kept while the export reads it: a track doesn't keep its asset.
        let picture = AVURLAsset(url: frames)
        let composition = AVMutableComposition()
        guard let videoTrack = try await picture.loadTracks(withMediaType: .video).first,
              let audioTrack = try await sound.loadTracks(withMediaType: .audio).first,
              let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw CocoaError(.fileReadCorruptFile) }
        try video.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: videoTrack, at: .zero)
        try audio.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: audioTrack, at: .zero)
        let url = URL.temporaryDirectory.appending(path: "caption-language-\(UUID().uuidString).mov")
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try await session.export(to: url, as: .mov)
        withExtendedLifetime((picture, sound)) {}
        return url
    }
}
