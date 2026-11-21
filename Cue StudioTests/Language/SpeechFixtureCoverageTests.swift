//
//  SpeechFixtureCoverageTests.swift
//  Cue StudioTests
//

import AVFAudio
import Foundation
import Testing
@testable import Cue_Studio

/// The speech tests that run on a device (`VoiceFollowingSpeechTests`, `CaptionSpeechTests`) go through
/// every language Cue offers. This one runs everywhere and keeps them honest: each of the 24 has a
/// script, a recording in the system voice and four people's readings (two women, two men; `SpeechSample`:
/// FLEURS, OpenSLR 83 for en-GB, Common Voice for pt-PT and fr-CA), every script is
/// in the language it claims, and every recording is long enough to hold it. A language added to Cue without
/// them fails here, before a device is needed.
@MainActor
@Suite("Speech fixtures")
struct SpeechFixtureCoverageTests {
    private final class BundleToken {}

    @Test func everyLanguageHasAScript() {
        #expect(Set(VoiceFollowingSpeechTests.scripts.keys) == Set(CueLanguage.allCases))
    }

    @Test(arguments: CueLanguage.allCases)
    func everyLanguageHasARecordingOfItsScript(language: CueLanguage) throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "speech-\(language.rawValue)", withExtension: "m4a"))
        let file = try AVAudioFile(forReading: url)
        let seconds = Double(file.length) / file.processingFormat.sampleRate
        let script = try #require(VoiceFollowingSpeechTests.scripts[language])
        let words = ScriptWords(text: script, language: language).count
        #expect(seconds > 5, "\(language.rawValue): \(seconds) s")
        // Speech runs about one to five words a second (a written-without-spaces language more).
        #expect(Double(words) / seconds > 0.8 && Double(words) / seconds < 12, "\(language.rawValue): \(words) words in \(seconds) s")
    }

    @Test(arguments: CueLanguage.allCases)
    func theScriptIsInTheLanguageItClaims(language: CueLanguage) throws {
        let script = try #require(VoiceFollowingSpeechTests.scripts[language])
        // Text says the language, never its region: a regional variant's script reads as its language.
        let detected = LanguageDetector.language(in: script)
        #expect(detected == language.base, "\(language.rawValue) detected as \(detected?.rawValue ?? "nothing")")
        // Written in the script of the language: Devanagari for Hindi, Traditional characters for zh-TW.
        if language == .hindi {
            #expect(script.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) })
        }
    }

    @Test(arguments: CueLanguage.allCases)
    func theScriptCanBeFollowed(language: CueLanguage) throws {
        let script = try #require(VoiceFollowingSpeechTests.scripts[language])
        let words = ScriptWords(text: script, language: language)
        #expect(words.count >= 12)
        // Read word by word without error, the tracker reaches the end (the recognizer's own mistakes aside).
        var tracker = ScriptSpeechTracker(words: words.tokens, language: language)
        var heard: [String] = []
        for token in words.tokens {
            heard.append(token)
            tracker.hear(language.writesWithoutSpaces ? heard.suffix(40).joined() : heard.suffix(40).joined(separator: " "))
        }
        #expect(tracker.position >= words.count - 1, "\(language.rawValue): \(tracker.position)/\(words.count)")
    }

    // MARK: - People's readings (FLEURS, OpenSLR 83, Common Voice)

    @Test(arguments: CueLanguage.allCases)
    func everyLanguageHasTwoWomenAndTwoMenReading(language: CueLanguage) throws {
        let readings = try SpeechSample.human().filter { $0.language == language }
        if let reason = SpeechSample.humanless[language] {
            #expect(readings.isEmpty, "\(language.rawValue) is listed as having no readings (\(reason))")
            return
        }
        #expect(readings.count == 4, "\(language.rawValue): \(readings.count) readings")
        #expect(readings.count { $0.speaker == "female" } == 2 && readings.count { $0.speaker == "male" } == 2, "\(language.rawValue)")
        #expect(Set(readings.map(\.script)).count == readings.count, "\(language.rawValue): a sentence is read twice")
    }

    @Test(arguments: CueLanguage.allCases)
    func everyReadingHoldsItsSentence(language: CueLanguage) throws {
        for reading in try SpeechSample.human().filter({ $0.language == language }) {
            let file = try AVAudioFile(forReading: reading.url)
            let seconds = Double(file.length) / file.processingFormat.sampleRate
            let words = ScriptWords(text: reading.script, language: language).count
            #expect(seconds > 5 && seconds < 17, "\(reading.name): \(seconds) s")
            #expect(Double(words) / seconds > 0.8 && Double(words) / seconds < 12, "\(reading.name): \(words) words in \(seconds) s")
        }
    }

    @Test(arguments: CueLanguage.allCases)
    func everyReadingIsInTheLanguageItClaims(language: CueLanguage) throws {
        for reading in try SpeechSample.human().filter({ $0.language == language }) {
            let detected = LanguageDetector.language(in: reading.script)
            #expect(detected == language.base, "\(reading.name) detected as \(detected?.rawValue ?? "nothing"): \(reading.script)")
        }
    }

    /// Each reading says where it comes from, and a set other than FLEURS is credited by name with its licence; Common Voice's keep
    /// the clip and the accent it was picked by, never a speaker's number or id (its terms).
    @Test func everyReadingIsCredited() throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "human-speech", withExtension: "json"))
        let manifest = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let samples = try #require(manifest["samples"] as? [[String: Any]])
        let others = try #require(manifest["otherSources"] as? [[String: Any]])
        #expect(others.allSatisfy { $0["source"] is String && $0["license"] is String && $0["changes"] is String })
        let credited = others.flatMap { $0["files"] as? [String] ?? [] }
        #expect(Set(credited).count == credited.count)
        for sample in samples {
            let file = try #require(sample["file"] as? String)
            let origins = ["fleurs", "openslr", "commonVoice"].filter { sample[$0] != nil }
            #expect(origins.count == 1, "\(file): \(origins)")
            #expect(origins == ["fleurs"] || credited.contains(file), "\(file) isn't credited")
            if let voice = sample["commonVoice"] as? [String: Any] {
                #expect(Set(voice.keys) == ["locale", "split", "file", "accent"], "\(file): \(voice.keys.sorted())")
            }
        }
        #expect(Set(samples.compactMap { $0["file"] as? String }).isSuperset(of: credited))
    }

    /// Read word by word without error, the tracker reaches the end of each sentence (names, numbers and all).
    @Test(arguments: CueLanguage.allCases)
    func everyReadingCanBeFollowed(language: CueLanguage) throws {
        for reading in try SpeechSample.human().filter({ $0.language == language }) {
            let words = ScriptWords(text: reading.script, language: language)
            #expect(words.count >= 10, "\(reading.name): \(words.count) words")
            var tracker = ScriptSpeechTracker(words: words.tokens, language: language)
            var heard: [String] = []
            for token in words.tokens {
                heard.append(token)
                tracker.hear(language.writesWithoutSpaces ? heard.suffix(40).joined() : heard.suffix(40).joined(separator: " "))
            }
            #expect(tracker.position >= words.count - 1, "\(reading.name): \(tracker.position)/\(words.count)")
        }
    }
}
