//
//  CaptionRegionDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// Captions on an iPhone whose language and region don't go together (English in Turkey: "en-TR"), on this device. The recognizers know
/// a few regions of a language, and the system picks which one stands in for the others: English in Turkey is heard by the British
/// model, "English" picked by hand by the American one, and each is a download of its own. The practice script of the first flight,
/// read by a system voice, has to come back as captions both ways, the first time too. Opt-in (`TEST_RUNNER_CUE_SPEECH_E2E=1`,
/// `TEST_RUNNER_CUE_REGIONS=en-TR,en-ZA` for some of them).
@Suite(
    "Captions on an iPhone in another region",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
@MainActor
struct CaptionRegionDeviceTests {
    private nonisolated static let regions: [String] = ProcessInfo.processInfo.environment["CUE_REGIONS"]?.split(separator: ",").map(String.init) ?? [
        "en-TR", "en-IT", "en-001", "en-IE", "en-ZA", "en-SG", "en-NZ", "en-IN", "en-AU", "en-CA", "es-TR", "es-CL", "fr-TR", "fr-BE", "de-TR",
        "de-CH", "it-TR", "pt-TR", "pt-AO",
    ]

    @Test(arguments: regions)
    func theScriptReadOutLoudIsCaptioned(phone: String) async throws {
        KeepScreenAwake.enable()
        let spoken = try #require(CueLanguage.matching(languageCode: phone)?.base)
        let text = Self.scripts[spoken] ?? Self.scripts[.english] ?? ""
        let audio = try await Self.reading(text, in: spoken)
        defer { try? FileManager.default.removeItem(at: audio) }
        let script = Script(title: "", text: text, platform: .tiktok)
        let defaults = try #require(UserDefaults(suiteName: "caption-region-\(UUID().uuidString)"))
        let languages = LanguageService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: [phone, "tr-TR"]))
        let service = TakeEditService(sounds: RecordingSoundCache(), myWords: FakeMyWordsStore())
        for (way, request) in [("automatic", languages.captionRequest(for: script)), ("picked", .language(spoken))] {
            guard case .success(let route) = await SpeechLocaleResolver().resolve(request, scriptText: text) else {
                Issue.record("\(phone) \(way): no recognizer")
                continue
            }
            let status = await AppleSpeechLocaleCatalog().assetStatus(of: route)
            let reserved = await AssetInventory.reservedLocales.map { $0.identifier(.bcp47) }
            let started = ContinuousClock.now
            let steps = ProgressSteps()
            let result: String
            do {
                let outcome = try await service.captions(
                    forVideoAt: audio, script: text, language: request, spokenAmong: languages.likelySpokenLanguages(for: script),
                    progress: { steps.take($0) }
                )
                if case .captions(let lines, let transcript) = outcome {
                    result = "\(transcript.words.count) words in \(transcript.languageCode) “\(lines.map(\.text).joined(separator: " | ").prefix(90))”"
                    #expect(Double(transcript.words.count) > Double(text.split(separator: " ").count) * 0.7, "\(phone) \(way)")
                } else {
                    result = "NO CAPTIONS \(outcome)"
                    Issue.record("\(phone) \(way): \(outcome)")
                }
            } catch {
                result = "FAILED \((error as NSError).domain) \((error as NSError).code) \(error)"
                Issue.record("\(phone) \(way): \(error)")
            }
            let took = String(format: "%.1f", (ContinuousClock.now - started) / .seconds(1))
            print("REGION \(phone) \(way): \(route.engine) \(route.locale.identifier(.bcp47)) model \(status) places \(reserved) · \(took) s · \(steps.summary) · \(result)")
        }
    }

    private static let scripts: [CueLanguage: String] = [
        .english: OnboardingScript.practice().text,
        .spanish: "Una idea está bien. Verla convertida en vídeo es todavía mejor. Cue Studio me ayuda a escribirla y a grabarla aquí mismo.",
        .french: "Une idée, c'est bien. La voir devenir une vidéo, c'est encore mieux. Cue Studio m'aide à l'écrire et à la filmer ici.",
        .german: "Eine Idee ist gut. Zu sehen, wie sie ein Video wird, ist noch besser. Cue Studio hilft mir beim Schreiben und beim Filmen.",
        .italian: "Un'idea va bene. Vederla diventare un video è ancora meglio. Cue Studio mi aiuta a scriverla e a registrarla qui.",
        .portugueseBrazil: "Uma ideia é boa. Ver ela virar um vídeo é ainda melhor. O Cue Studio me ajuda a escrever e a gravar aqui mesmo.",
    ]

    /// What captions said they were doing, in the order it first happened.
    private final class ProgressSteps: @unchecked Sendable {
        private let lock = NSLock()
        private var steps: [String] = []

        func take(_ progress: CaptionProgress) {
            let name = switch progress {
            case .preparing: "preparing"
            case .findingLanguage: "finding"
            case .downloading: "downloading"
            case .transcribing: "listening"
            }
            lock.withLock { if steps.last != name { steps.append(name) } }
        }

        var summary: String { lock.withLock { steps.joined(separator: ">") } }
    }

    /// `text` read by one of the system's voices, as a file with sound only.
    private static func reading(_ text: String, in language: CueLanguage) async throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "reading-\(UUID().uuidString).m4a")
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language.speechLocale.identifier(.bcp47))
        nonisolated(unsafe) var file: AVAudioFile?
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            nonisolated(unsafe) var isDone = false
            synthesizer.write(utterance) { buffer in
                guard !isDone else { return }
                guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
                    isDone = true
                    file = nil
                    continuation.resume()
                    return
                }
                if file == nil {
                    file = try? AVAudioFile(
                        forWriting: url,
                        settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: buffer.format.sampleRate, AVNumberOfChannelsKey: 1],
                        commonFormat: buffer.format.commonFormat, interleaved: buffer.format.isInterleaved
                    )
                }
                try? file?.write(from: buffer)
            }
        }
        return url
    }
}
