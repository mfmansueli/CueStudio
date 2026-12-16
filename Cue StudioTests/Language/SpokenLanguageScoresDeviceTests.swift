//
//  SpokenLanguageScoresDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import NaturalLanguage
import Speech
import Testing
@testable import Cue_Studio

/// How well each recognizer that rates its words understands every language on this device, the numbers
/// `SpokenLanguageIdentifier`'s limits come from: the language spoken has to score well above what any other recognizer gives it.
/// One recognizer a case hears four people in each language (`SpeechSample.human`), and its own language again under noise and
/// music, as takes are recorded. With `TEST_RUNNER_CUE_REAL_TAKES=pt-BR` (the language the takes are spoken in) it also hears the
/// newest takes of this iPhone, only read, and logs their scores, never their words. Opt-in:
/// `TEST_RUNNER_CUE_SPOKEN_SCORES=1`; `TEST_RUNNER_CUE_SPOKEN_RECOGNIZERS=en-US,de-DE` for a few recognizers.
@Suite(
    "Spoken language scores on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPOKEN_SCORES"] != nil)
)
struct SpokenLanguageScoresDeviceTests {
    /// What is laid under a voice, and how far under it (dB).
    private enum Background: CaseIterable {
        case noise15, noise8, music12, music6

        var under: Float {
            switch self {
            case .noise15: 15
            case .noise8: 8
            case .music12: 12
            case .music6: 6
            }
        }

        var isMusic: Bool { self == .music12 || self == .music6 }
    }

    private static var recognizers: [CueLanguage] {
        let listed = ProcessInfo.processInfo.environment["CUE_SPOKEN_RECOGNIZERS"]?.split(separator: ",").map(String.init)
        return CueLanguage.bases.filter { listed?.contains($0.rawValue) ?? true }
    }

    @Test(arguments: recognizers)
    func scoresOfEveryLanguage(recognizer: CueLanguage) async throws {
        await KeepScreenAwake.enable()
        guard case .success(let route) = await SpeechLocaleResolver().resolve(.language(recognizer)), route.engine == .transcriber else {
            try Test.cancel("\(recognizer.rawValue) not measured: only dictation hears it on this device")
        }
        for sample in try SpeechSample.human() {
            await report(sample.url, as: "\(sample.language.rawValue) \(sample.name)", recognizer: recognizer)
            guard sample.language.base == recognizer else { continue }
            for background in Background.allCases {
                let mixed = try Self.mix(sample.url, with: background)
                await report(mixed, as: "\(sample.language.rawValue) \(sample.name)+\(background)", recognizer: recognizer)
                try? FileManager.default.removeItem(at: mixed)
            }
        }
        guard let spoken = ProcessInfo.processInfo.environment["CUE_REAL_TAKES"] else { return }
        for (index, take) in Self.newestTakes().enumerated() {
            guard let audio = try? await AudioTrackExtractor.extract(from: take) else { continue }
            await report(audio, as: "\(spoken) take-\(index + 1)", recognizer: recognizer)
            try? FileManager.default.removeItem(at: audio)
        }
    }

    /// The same for the dictation models, which give no reliable confidence of their own: what they write, and how surely it reads as
    /// the language they listen in.
    @Test(arguments: recognizers)
    func writingOfEveryDictation(recognizer: CueLanguage) async throws {
        await KeepScreenAwake.enable()
        // `TEST_RUNNER_CUE_SPOKEN_DICTATION=1` measures it in every language, as a device without the transcriber (an older iPad) hears them.
        let everyLanguage = ProcessInfo.processInfo.environment["CUE_SPOKEN_DICTATION"] != nil
        guard let route = await Self.dictation(for: recognizer, everyLanguage: everyLanguage) else {
            try Test.cancel("\(recognizer.rawValue) not measured: the transcriber hears it on this device")
        }
        for sample in try SpeechSample.human() {
            await reportDictation(sample.url, as: "\(sample.language.rawValue) \(sample.name)", recognizer: recognizer, locale: route.locale)
            guard sample.language.base == recognizer else { continue }
            for background in Background.allCases {
                let mixed = try Self.mix(sample.url, with: background)
                await reportDictation(mixed, as: "\(sample.language.rawValue) \(sample.name)+\(background)", recognizer: recognizer, locale: route.locale)
                try? FileManager.default.removeItem(at: mixed)
            }
        }
    }

    private static func dictation(for language: CueLanguage, everyLanguage: Bool) async -> SpeechRoute? {
        if everyLanguage {
            return await DictationTranscriber.supportedLocale(equivalentTo: language.speechLocale)
                .map { SpeechRoute(engine: .dictation, locale: $0, language: language) }
        }
        guard case .success(let route) = await SpeechLocaleResolver().resolve(.language(language)), route.engine == .dictation else { return nil }
        return route
    }

    private func reportDictation(_ audio: URL, as name: String, recognizer: CueLanguage, locale: Locale) async {
        do {
            guard let clip = try SpokenLanguageIdentifier.clip(of: audio) else { return print("DICT \(recognizer.rawValue) \(name): no speech") }
            defer { try? FileManager.default.removeItem(at: clip) }
            let module = DictationTranscriber(
                locale: locale, contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.transcriptionConfidence]
            )
            await SpeechLocaleReservation.reserve(locale)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) { try await request.downloadAndInstall() }
            let collector = Task {
                var text = ""
                var rated: [Double] = [], unrated = 0
                for try await result in module.results {
                    text += String(result.text.characters) + " "
                    for run in result.text.runs where !String(result.text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if let confidence = run.transcriptionConfidence { rated.append(confidence) } else { unrated += 1 }
                    }
                }
                return (text, rated, unrated)
            }
            let analyzer = SpeechAnalyzer(modules: [module])
            if let last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: clip)) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            let (text, rated, unrated) = try await collector.value
            let reader = NLLanguageRecognizer()
            reader.processString(text)
            let guesses = reader.languageHypotheses(withMaximum: 3).sorted { $0.value > $1.value }
                .map { "\($0.key.rawValue)=\(String(format: "%.2f", $0.value))" }.joined(separator: ",")
            let mean = rated.isEmpty ? -1 : rated.reduce(0, +) / Double(rated.count)
            let words = text.split(whereSeparator: \.isWhitespace).count
            print(
                "DICT \(recognizer.rawValue) \(name): \(String(format: "%.3f", mean)) rated \(rated.count) unrated \(unrated) words \(words)"
                    + " reads \(guesses) · “\(text.prefix(70))”"
            )
        } catch {
            print("DICT \(recognizer.rawValue) \(name): failed \((error as NSError).domain) \((error as NSError).code)")
        }
    }

    private func report(_ audio: URL, as name: String, recognizer: CueLanguage) async {
        do {
            guard let clip = try SpokenLanguageIdentifier.clip(of: audio) else { return print("SCORE \(recognizer.rawValue) \(name): no speech") }
            defer { try? FileManager.default.removeItem(at: clip) }
            let score = try await RecognizerLanguageListener().score(of: clip, in: recognizer, mayDownload: true, progress: nil)
            print("SCORE \(recognizer.rawValue) \(name): \(score.map { String(format: "%.3f %d", $0.confidence, $0.words) } ?? "unjudged") \(score?.writtenIn?.rawValue ?? "?")")
        } catch {
            print("SCORE \(recognizer.rawValue) \(name): failed \((error as NSError).domain) \((error as NSError).code)")
        }
    }

    private static func newestTakes() -> [URL] {
        let folder = URL.applicationSupportDirectory.appending(path: "Takes", directoryHint: .isDirectory)
        let files = ((try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles
        )) ?? []).filter { ["mov", "mp4"].contains($0.pathExtension.lowercased()) }
        let dated = files.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        return dated.sorted { $0.1 > $1.1 }.prefix(12).map(\.0)
    }

    /// `voice` with a background under it: steady noise, or a song of Cue's own library.
    private static func mix(_ voice: URL, with background: Background) throws -> URL {
        let (samples, rate) = try read(voice)
        var bed: [Float]
        if background.isMusic {
            let song = try #require(Bundle.main.urls(forResourcesWithExtension: "m4a", subdirectory: nil)?.max { $0.path < $1.path })
            let (music, musicRate) = try read(song)
            let offset = musicRate * 8
            bed = samples.indices.map { music[Int(offset + Double($0) / rate * musicRate) % music.count] }
        } else {
            // Brown-ish noise: a room or a street is louder in its low end than white noise.
            var generator = SystemRandomNumberGenerator()
            var last: Float = 0
            bed = samples.indices.map { _ in
                last = last * 0.9 + Float.random(in: -1...1, using: &generator) * 0.3
                return last
            }
        }
        let level = { (values: [Float]) in sqrt(values.reduce(0) { $0 + $1 * $1 } / Float(max(1, values.count))) }
        let gain = level(samples) / max(level(bed), 1e-6) * pow(10, -background.under / 20)
        bed = bed.map { $0 * gain }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)))
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for index in samples.indices { buffer.floatChannelData?[0][index] = max(-1, min(1, (samples[index] + bed[index]) * 0.8)) }
        let url = URL.temporaryDirectory.appending(path: "mixed-\(UUID().uuidString).caf")
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        return url
    }

    private static func read(_ url: URL) throws -> (samples: [Float], rate: Double) {
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let channel = try #require(buffer.floatChannelData?[0])
        return (Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))), file.processingFormat.sampleRate)
    }
}
