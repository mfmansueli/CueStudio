//
//  CaptionEndDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import CoreMedia
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// The last seconds of one of the creator's own spoken takes, heard the way captions hear it, on a COPY (the take in Takes is only
/// read): what the transcriber and dictation give, result by result, through the app's reader (`AudioFileAnalyzerInput`) and through
/// the system's, then the words `CaptionTranscriber` keeps and the lines `CaptionBuilder` makes of them. Only the words of the last
/// `window` seconds are printed (`CAPTION END`), never the rest of what was said. Opt-in and on a device:
/// `CUE_DEVICE=… TEST_RUNNER_CUE_REAL_TAKE=<file in Takes> scripts/test.sh device CaptionEndDeviceTests`; cuts of the same take copied
/// into the app's Documents are heard too with `TEST_RUNNER_CUE_CAPTION_END_ALSO=cut1.mov,cut2.mov` (their script is the take's).
@Suite(
    "Caption end on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_CAPTION_END"] != nil),
    .timeLimit(.minutes(10))
)
@MainActor
struct CaptionEndDeviceTests {
    /// Seconds before the end of the sound whose words are printed.
    private static let window: TimeInterval = 3.2
    private static let environment = ProcessInfo.processInfo.environment

    @Test func theEndOfARealTake() async throws {
        KeepScreenAwake.enable()
        let name = try #require(Self.environment["CUE_REAL_TAKE"], "TEST_RUNNER_CUE_REAL_TAKE=<a take's file name in Takes>")
        let takes = URL.applicationSupportDirectory.appending(path: "Takes", directoryHint: .isDirectory)
        let records = try JSONDecoder.library.decode(LossyList<Take>.self, from: Data(contentsOf: takes.appending(path: "takes.json"))).elements
        let script = try #require(records.first { $0.fileName == name }?.scriptReference, "\(name) has no script")
        let language = SpeechLanguageRequest(
            voiceFollowing: nil, scriptLanguage: script.language, scriptText: script.text, systemLanguages: Locale.preferredLanguages
        )
        var files = [takes.appending(path: name)]
        for cut in (Self.environment["CUE_CAPTION_END_ALSO"] ?? "").split(separator: ",") {
            files.append(URL.documentsDirectory.appending(path: String(cut)))
        }
        for original in files {
            guard FileManager.default.fileExists(atPath: original.path(percentEncoded: false)) else {
                print("CAPTION END \(original.lastPathComponent) · not on this iPhone")
                continue
            }
            try await hear(original, script: script.text, language: language)
        }
    }

    // MARK: - Steps

    private func hear(_ original: URL, script: String, language: SpeechLanguageRequest) async throws {
        let label = original.lastPathComponent
        let copy = URL.temporaryDirectory.appending(path: "caption-end-\(UUID().uuidString).\(original.pathExtension)")
        try FileManager.default.copyItem(at: original, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        // The sound as the editor hears it (`RecordingSoundCache.audio(of:)`).
        let audio = try await AudioTrackExtractor.extract(from: copy)
        defer { try? FileManager.default.removeItem(at: audio) }
        let asset = AVURLAsset(url: copy)
        let video = try await asset.load(.duration).seconds
        let track = try await asset.loadTracks(withMediaType: .audio).first
        let trackRange = try await track?.load(.timeRange)
        let file = try AVAudioFile(forReading: audio)
        let rate = file.processingFormat.sampleRate
        let stated = Double(file.length) / rate
        let held = try Self.framesHeld(audio)
        print(String(
            format: "CAPTION END %@ · video %.3f s · its sound track %.3f–%.3f s · m4a states %.3f s, holds %.3f s (%.0f Hz, %d ch)",
            label, video, trackRange?.start.seconds ?? -1, trackRange?.end.seconds ?? -1, stated, Double(held) / rate, rate,
            Int(file.processingFormat.channelCount)
        ))
        let from = stated - Self.window
        if let levels = try? AudioLevelReader.levels(of: audio, interval: 0.05) {
            let spoken = TranscriptTimingCheck.spokenSpan(levels: levels, interval: 0.05)
            print(String(format: "CAPTION END %@ · voice %.2f–%.2f s", label, spoken?.start ?? -1, spoken?.end ?? -1))
        }

        guard case .success(let route) = await SpeechLocaleResolver().resolve(
            language, scriptText: SpeechLocaleResolver.writing(of: script, for: language)
        ) else { Issue.record("no recognizer for \(language)"); return }
        await SpeechLocaleReservation.reserve(route.locale)
        let terms = RecognitionHints.merged(script: ScriptVocabulary.terms(in: script, language: route.language), myWords: [])
        let code = route.locale.language.languageCode?.identifier ?? "en"
        let foreign = ScriptLanguageRuns.foreignCodes(in: ScriptLanguageRuns.reading(of: script, language: route.language), besides: code)
        print("CAPTION END \(label) · \(route.engine) in \(route.locale.identifier), \(terms.count) terms, other languages in the script: \(foreign)")

        // The two recognizers as captions run them: one analysis, the app's reader, the script's terms.
        let transcriber = Self.transcriber(route.locale)
        let dictationLocale = await DictationTranscriber.supportedLocale(equivalentTo: route.locale)
        if let dictationLocale {
            let dictation = Self.dictation(dictationLocale)
            do {
                let both = try await Self.results(
                    audio, modules: [transcriber, dictation], streams: [Self.stream(transcriber.results), Self.stream(dictation.results)],
                    terms: terms, appReader: true, from: from
                )
                print("CAPTION END \(label) · both, app's reader · transcriber:\n" + both[0].joined(separator: "\n"))
                print("CAPTION END \(label) · both, app's reader · dictation:\n" + both[1].joined(separator: "\n"))
            } catch {
                print("CAPTION END \(label) · both, app's reader · failed: \(error)")
            }
        }
        // The transcriber alone, through the app's reader and through the system's, and without the script's terms.
        for (appReader, hinted) in [(true, true), (false, true), (true, false)] {
            let alone = Self.transcriber(route.locale)
            let reader = (appReader ? "app's" : "system's") + (hinted ? "" : ", no terms")
            do {
                let heard = try await Self.results(
                    audio, modules: [alone], streams: [Self.stream(alone.results)], terms: hinted ? terms : [], appReader: appReader, from: from
                )
                print("CAPTION END \(label) · transcriber alone, \(reader) reader:\n" + heard[0].joined(separator: "\n"))
            } catch {
                print("CAPTION END \(label) · transcriber alone, \(reader) reader · failed: \(error)")
            }
        }

        // What captions keep: the words, then the lines.
        let transcript = try await CaptionTranscriber.transcript(in: audio, language: language, script: script)
        let words = transcript.words.map { CaptionWord(text: $0.text, start: $0.start, end: $0.end, isEstimated: $0.isEstimated) }
        let last = words.filter { $0.end > from }.map(Self.timed).joined(separator: " ")
        print("CAPTION END \(label) · CaptionTranscriber (\(transcript.languageCode), unheard \(transcript.unheardLanguages)), \(words.count) words; "
              + "the last ones: \(last)")
        let lines = CaptionBuilder.captions(heard: words, script: script, language: CueLanguage.matching(languageCode: transcript.languageCode))
        for line in lines where line.end > from {
            print(String(format: "CAPTION END %@ · line %.2f–%.2f “%@” · ", label, line.start, line.end, line.text)
                  + line.words.map(Self.timed).joined(separator: " "))
        }
        #expect(!words.isEmpty, "\(label): no words")
    }

    // MARK: - Recognizers

    private static func transcriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
    }

    private static func dictation(_ locale: Locale) -> DictationTranscriber {
        DictationTranscriber(locale: locale, contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
    }

    /// A module's results as (stretch, text).
    private static func stream<Results: AsyncSequence & Sendable>(
        _ results: Results
    ) -> AsyncThrowingStream<(CMTimeRange, AttributedString), any Error> where Results.Element: Sendable {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await result in results {
                        if let transcribed = result as? SpeechTranscriber.Result {
                            continuation.yield((transcribed.range, transcribed.text))
                        } else if let dictated = result as? DictationTranscriber.Result {
                            continuation.yield((dictated.range, dictated.text))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One analysis of `audio` by `modules` and, for each stream, its results that reach past `from`: "[start–end] word@start–end …",
    /// only the words past `from` (a run without a time says so).
    private static func results(
        _ audio: URL, modules: [any SpeechModule], streams: [AsyncThrowingStream<(CMTimeRange, AttributedString), any Error>],
        terms: [String], appReader: Bool, from: TimeInterval
    ) async throws -> [[String]] {
        for module in modules {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) { try await request.downloadAndInstall() }
        }
        let collectors = streams.map { stream in
            Task {
                var lines: [String] = []
                var count = 0
                for try await (range, text) in stream {
                    count += 1
                    guard range.end.seconds > from else { continue }
                    var words: [String] = []
                    for run in text.runs {
                        let said = String(text[run.range].characters).trimmingCharacters(in: .whitespaces)
                        guard !said.isEmpty else { continue }
                        guard let time = text[run.range].audioTimeRange else {
                            words.append("\(said)@untimed")
                            continue
                        }
                        guard time.end.seconds > from else { continue }
                        words.append(said + String(format: "@%.2f–%.2f", time.start.seconds, time.end.seconds))
                    }
                    lines.append(String(format: "  #%d [%.2f–%.2f] ", count, range.start.seconds, range.end.seconds) + words.joined(separator: " "))
                }
                lines.append("  (\(count) results)")
                return lines
            }
        }
        let analyzer = SpeechAnalyzer(modules: modules)
        if !terms.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = terms
            try? await analyzer.setContext(context)
        }
        let last: CMTime?
        if appReader {
            let format = try #require(try await AudioFileAnalyzerInput.format(of: audio, for: modules))
            try await analyzer.prepareToAnalyze(in: format)
            last = try await analyzer.analyzeSequence(AudioFileAnalyzerInput(url: audio, format: format))
        } else {
            last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: audio))
        }
        print(String(format: "CAPTION END · the analysis read up to %.3f s", last?.seconds ?? -1))
        if let last { try await analyzer.finalizeAndFinish(through: last) } else { await analyzer.cancelAndFinishNow() }
        var heard: [[String]] = []
        for collector in collectors { heard.append(try await collector.value) }
        return heard
    }

    // MARK: - Helpers

    /// Frames `AVAudioFile` really reads from `url`.
    private static func framesHeld(_ url: URL) throws -> AVAudioFramePosition {
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096))
        var frames: AVAudioFramePosition = 0
        while try file.readNext(into: buffer) { frames += AVAudioFramePosition(buffer.frameLength) }
        return frames
    }

    private static func timed(_ word: CaptionWord) -> String {
        word.text + String(format: "@%.2f–%.2f", word.start, word.end) + (word.isEstimated ? "~" : "")
    }
}
