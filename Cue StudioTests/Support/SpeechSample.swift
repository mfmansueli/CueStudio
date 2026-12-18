//
//  SpeechSample.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A recording the device speech suites play and the script it reads. Two kinds of voice: Apple's system voice reading the
/// language's own script (`Fixtures/Speech/speech-<language>.m4a`, `VoiceFollowingSpeechTests.scripts`), and people reading a
/// sentence (`Fixtures/Speech/Human`, listed in `human-speech.json` with each set's credit: four a language, two women and two
/// men): Google's FLEURS (CC BY 4.0) for the twenty languages and es-MX, Google's OpenSLR 83 (UK English accents, CC BY-SA 4.0)
/// for en-GB, Mozilla Common Voice 27.0 (CC0, speakers whose own accent is Portugal's or Canada's) for pt-PT and fr-CA.
/// `TEST_RUNNER_CUE_SPEECH_VOICE` picks what a run plays: `synthetic` (the default), `human` or `both`.
///
/// The system voices say the recognizers and timings work; people say how well they hear real voices, accents and pace. All
/// three sets are read speech, so they still aren't a creator talking freely, with music or in the street.
struct SpeechSample: Sendable, CustomTestStringConvertible {
    enum Voice: String, Sendable {
        case synthetic, human
    }

    let language: CueLanguage
    /// The recording's name in the test bundle, which also names it in the report.
    let name: String
    let script: String
    let voice: Voice
    /// Who reads it, for a person ("female", "male").
    let speaker: String?
    /// Where the reading comes from when it isn't FLEURS, and what isn't an exact match for the language (FLEURS has Latin
    /// American Spanish for es-ES, …).
    let note: String?
    let url: URL

    var testDescription: String { name }

    /// How the report names it: "human-pt-BR-1 (male)".
    var label: String { speaker.map { "\(name) (\($0))" } ?? name }

    private final class BundleToken {}

    private static var bundle: Bundle { Bundle(for: BundleToken.self) }

    /// The voices this run plays.
    static var voices: [Voice] {
        switch ProcessInfo.processInfo.environment["CUE_SPEECH_VOICE"] {
        case "human": [.human]
        case "both": [.synthetic, .human]
        default: [.synthetic]
        }
    }

    /// The languages this run plays: `TEST_RUNNER_CUE_SPEECH_LANGUAGES=ko-KR,pt-BR` for a few, all of them otherwise.
    static func isPlayed(_ language: CueLanguage) -> Bool {
        guard let listed = ProcessInfo.processInfo.environment["CUE_SPEECH_LANGUAGES"], !listed.isEmpty else { return true }
        return listed.split(separator: ",").contains { $0.trimmingCharacters(in: .whitespaces) == language.rawValue }
    }

    /// The one reading a suite that reads once plays in `language`: a person's with `CUE_SPEECH_VOICE=human` (the
    /// `CUE_SPEECH_READING`th, the first by default), the system voice otherwise. The old recognizer (dictation) doesn't follow the
    /// system voice in pt-BR at all, while it follows all four people (iPad Pro, 18/12/2026, `VoiceFollowingRelockDeviceTests`).
    static func reading(of language: CueLanguage) throws -> SpeechSample {
        guard voices == [.human] else { return try synthetic(of: language) }
        let people = try human().filter { $0.language == language }
        let index = (Int(ProcessInfo.processInfo.environment["CUE_SPEECH_READING"] ?? "") ?? 1) - 1
        return try #require(people.indices.contains(index) ? people[index] : people.first, "\(language.rawValue) has no person's reading")
    }

    /// The people's readings of `language`, or only the `CUE_SPEECH_READING`th (1–4) when the run names one.
    private static func readings(of language: CueLanguage) throws -> [SpeechSample] {
        let people = try human().filter { $0.language == language }
        guard let named = Int(ProcessInfo.processInfo.environment["CUE_SPEECH_READING"] ?? ""), people.indices.contains(named - 1) else { return people }
        return [people[named - 1]]
    }

    /// What this run plays in `language`.
    static func samples(of language: CueLanguage) throws -> [SpeechSample] {
        guard isPlayed(language) else { return [] }
        return try voices.flatMap { voice in
            switch voice {
            case .synthetic: [try synthetic(of: language)]
            case .human: try readings(of: language)
            }
        }
    }

    /// The system voice reading the language's script.
    static func synthetic(of language: CueLanguage) throws -> SpeechSample {
        let name = "speech-\(language.rawValue)"
        let script = try #require(VoiceFollowingSpeechTests.scripts[language], "\(language.rawValue) has no script")
        let url = try #require(bundle.url(forResource: name, withExtension: "m4a"), "\(language.rawValue) has no recording")
        return SpeechSample(language: language, name: name, script: script, voice: .synthetic, speaker: nil, note: nil, url: url)
    }

    /// The languages no free set of people reads yet, and why (their system voice still plays, `synthetic(of:)`). None today: FLEURS
    /// has one accent a language (en_us, fr_fr, pt_br, es_419; es-MX reads es_419's four people, as es-ES does), and the variants it
    /// lacks come from OpenSLR 83 (en-GB) and Common Voice (pt-PT, fr-CA).
    static let humanless: [CueLanguage: String] = [:]

    /// Every person's reading, in the manifest's order.
    static func human() throws -> [SpeechSample] {
        let listed = try #require(bundle.url(forResource: "human-speech", withExtension: "json"), "the human speech manifest is missing")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: listed))
        return try manifest.samples.map { entry in
            let language = try #require(CueLanguage(rawValue: entry.language), "\(entry.language) isn't a Cue language")
            let url = try #require(bundle.url(forResource: entry.file, withExtension: "m4a"), "\(entry.file) is missing")
            return SpeechSample(
                language: language, name: entry.file, script: entry.script, voice: .human, speaker: entry.voice, note: entry.note, url: url
            )
        }
    }

    private struct Manifest: Decodable {
        let samples: [ManifestEntry]
    }

    private struct ManifestEntry: Decodable {
        let language: String
        let file: String
        let script: String
        let voice: String
        let note: String?
    }
}
