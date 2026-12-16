//
//  SpeechWithoutPermissionDeviceUITests.swift
//  Cue StudioUITests
//

import AVFoundation
import Speech
import XCTest

/// What the recognizers captions use do in an app that was never given the Speech Recognition permission: the test runner is one. Cue
/// asks for it in the first flight, and a creator may say no, or bring in a video without ever being asked. Opt-in, on an iPhone (the
/// Simulator has no SpeechTranscriber): `CUE_DEVICE=<iPhone> TEST_RUNNER_CUE_SPEECH_PERMISSION=1 scripts/test.sh device-ui
/// SpeechWithoutPermissionDeviceUITests`.
final class SpeechWithoutPermissionDeviceUITests: XCTestCase {
    private static let english = Locale(identifier: "en-US")

    func testARecordingIsHeardWithoutThePermission() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CUE_SPEECH_PERMISSION"] == "1", "Opt-in: CUE_SPEECH_PERMISSION=1")
        print("SPEECH PERMISSION status \(SFSpeechRecognizer.authorizationStatus().rawValue) (0 not asked, 1 denied, 3 allowed)")
        for code in ["en-TR", "en-IT", "en-US", "en", "tr-TR", "en-001"] {
            let locale = Locale(identifier: code)
            let transcriber = await SpeechTranscriber.supportedLocale(equivalentTo: locale)?.identifier(.bcp47) ?? "none"
            let dictation = await DictationTranscriber.supportedLocale(equivalentTo: locale)?.identifier(.bcp47) ?? "none"
            print("SPEECH PERMISSION \(code): transcriber \(transcriber), dictation \(dictation)")
        }
        let audio = try await Self.reading("An idea is good. Seeing it become a video is even better. My idea gets to sound like me.")
        defer { try? FileManager.default.removeItem(at: audio) }
        _ = try? await AssetInventory.reserve(locale: Self.english)
        var heard: [String: String] = [:]
        for way in ["transcriber", "dictation", "both"] {
            heard[way] = await Self.hear(audio, way: way)
            print("SPEECH PERMISSION \(way): \(heard[way] ?? "")")
        }
        XCTAssertTrue(heard["transcriber"]?.localizedCaseInsensitiveContains("video") == true, heard["transcriber"] ?? "")
    }

    /// What was written, or the error's domain and code.
    private static func hear(_ audio: URL, way: String) async -> String {
        let transcriber = SpeechTranscriber(locale: english, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        let dictation = DictationTranscriber(
            locale: english, contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange]
        )
        let modules: [any SpeechModule] = switch way {
        case "transcriber": [transcriber]
        case "dictation": [dictation]
        default: [transcriber, dictation]
        }
        do {
            print("SPEECH PERMISSION \(way) model: \(await AssetInventory.status(forModules: modules))")
            if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) { try await request.downloadAndInstall() }
            let words = Task {
                var text = ""
                if way != "dictation" { for try await result in transcriber.results { text += String(result.text.characters) } }
                return text
            }
            let timed = Task {
                var text = ""
                if way != "transcriber" { for try await result in dictation.results { text += String(result.text.characters) } }
                return text
            }
            let analyzer = SpeechAnalyzer(modules: modules)
            if let last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: audio)) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            return try await [words.value, timed.value].filter { !$0.isEmpty }.joined(separator: " / ")
        } catch {
            let error = error as NSError
            return "FAILED \(error.domain) \(error.code) \(error.localizedDescription)"
        }
    }

    /// `text` read by one of the system's voices, as a file.
    private static func reading(_ text: String) async throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "reading-\(UUID().uuidString).caf")
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        let writer = ReadingWriter(url: url)
        await withCheckedContinuation { continuation in
            writer.finished = { continuation.resume() }
            synthesizer.write(utterance) { writer.take($0) }
        }
        if let error = writer.error { throw error }
        return url
    }
}
