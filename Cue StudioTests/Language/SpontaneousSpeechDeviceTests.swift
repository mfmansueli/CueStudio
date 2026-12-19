//
//  SpontaneousSpeechDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// People talking without a script, the way creators do (Mozilla's Common Voice Spontaneous Speech: hesitations, home microphones,
/// accents), through the same path as a take without one: on an iPhone in English, in the language spoken, and in another language.
/// The readings in `Fixtures/Speech` are cleaner than any of them. The recordings are never part of the repository: whoever runs it
/// puts them in the app's `Documents/SpokenEval` with an `index.json` (`file`, `language`, `text`, `accent`) and takes them away after.
/// Reports a line per recording and language and the totals; opt-in (`TEST_RUNNER_CUE_SPONTANEOUS=1`, `_LANGUAGES=tr,en`).
/// `TEST_RUNNER_CUE_SPONTANEOUS_CLEANUP=1` only takes the recordings away (`devicectl` can't delete a file in the app's container).
@Suite(
    "Spontaneous speech on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPONTANEOUS"] != nil)
)
@MainActor
struct SpontaneousSpeechDeviceTests {
    private nonisolated struct Recording: Decodable {
        var file: String
        var language: String
        var text: String
        var accent: String
    }

    private static let folder = URL.documentsDirectory.appending(path: "SpokenEval", directoryHint: .isDirectory)

    private static func recordings() throws -> [Recording] {
        let all = try JSONDecoder().decode([Recording].self, from: Data(contentsOf: folder.appending(path: "index.json")))
        let wanted = ProcessInfo.processInfo.environment["CUE_SPONTANEOUS_LANGUAGES"]?.split(separator: ",").map(String.init)
        return all.filter { wanted?.contains($0.language) ?? true }
    }

    /// How the iPhone is set for someone who speaks `spoken`, by name.
    private static func phones(for spoken: CueLanguage) -> [(name: String, languages: [String])] {
        let own = spoken.rawValue
        guard spoken != .english else { return [("in English", ["en-TR"]), ("in Turkish", ["tr-TR", "en-TR"]), ("in Portuguese", ["pt-BR"])] }
        return [("in its language", [own]), ("in English, its language listed", ["en-US", own]), ("in English only", ["en-US"])]
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CUE_SPONTANEOUS_CLEANUP"] == nil), .timeLimit(.minutes(20)))
    func theLanguageSpokenIsFound() async throws {
        KeepScreenAwake.enable()
        var totals: [String: (right: Int, asked: Int, kept: Int, wrong: Int)] = [:]
        for recording in try Self.recordings() {
            let spoken = try #require(CueLanguage.matching(languageCode: recording.language))
            let audio = Self.folder.appending(path: recording.file)
            for phone in Self.phones(for: spoken) {
                let defaults = try #require(UserDefaults(suiteName: "spontaneous-\(UUID().uuidString)"))
                let languages = LanguageService(defaults: defaults, store: InMemoryAppLanguageStore(systemLocalization: "en", systemLanguages: phone.languages))
                let candidates = languages.likelySpokenLanguages(for: nil)
                let started = ContinuousClock.now
                let found = try await SpokenLanguageIdentifier(listener: ReportingLanguageListener()).finding(in: audio, among: candidates)
                let took = String(format: "%.1f", (ContinuousClock.now - started) / .seconds(1))
                let key = "\(recording.language) \(phone.name)"
                var total = totals[key] ?? (0, 0, 0, 0)
                let verdict: String
                switch found {
                case .spoken(let language) where language.base == spoken.base: (verdict, total.right) = ("RIGHT", total.right + 1)
                case .spoken(let language): (verdict, total.wrong) = ("WRONG \(language.rawValue)", total.wrong + 1)
                case .notUnderstood: (verdict, total.asked) = ("ASKED", total.asked + 1)
                case .unsure where candidates.first?.base == spoken.base: (verdict, total.right) = ("RIGHT (unsure)", total.right + 1)
                case .unsure: (verdict, total.kept) = ("KEPT \(candidates.first?.rawValue ?? "")", total.kept + 1)
                }
                totals[key] = total
                print("SPONT \(recording.file) \(phone.name): \(verdict) · \(took) s · \(recording.accent)")
            }
        }
        for (key, total) in totals.sorted(by: { $0.key < $1.key }) {
            print("SPONT TOTAL \(key): right \(total.right) · asked \(total.asked) · kept the wrong one unasked \(total.kept) · wrong \(total.wrong)")
        }
    }

    /// The whole captions, in the language spoken: how many of the words said come out wrong (`CaptionErrorRate`).
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CUE_SPONTANEOUS_CLEANUP"] == nil), .timeLimit(.minutes(20)))
    func theWordsSaidComeBack() async throws {
        KeepScreenAwake.enable()
        for recording in try Self.recordings() where !recording.text.isEmpty {
            let spoken = try #require(CueLanguage.matching(languageCode: recording.language))
            let service = TakeEditService(sounds: RecordingSoundCache(), myWords: FakeMyWordsStore())
            do {
                let outcome = try await service.captions(
                    forVideoAt: Self.folder.appending(path: recording.file), script: "", language: .language(spoken), spokenAmong: [],
                    progress: { _ in }
                )
                guard case .captions(let lines, _) = outcome else {
                    print("WORDS \(recording.file): NO CAPTIONS \(outcome) · \(recording.accent)")
                    continue
                }
                let errors = CaptionErrorRate.of(lines.map(\.text), against: recording.text, language: spoken)
                // Lines whose times cross as heard: the edit shows them one at a time (`CaptionTimelineMapping`).
                let crossed = zip(lines, lines.dropFirst()).filter { $1.start < $0.end - 0.001 }.map { String(format: "%.2f", $0.end - $1.start) }
                print("WORDS \(recording.file): \(String(format: "%.2f", errors)) wrong · \(lines.count) lines, crossed \(crossed) · latin \(Self.latinShare(of: lines.map(\.text))) · \(recording.accent)")
            } catch {
                print("WORDS \(recording.file): FAILED \((error as NSError).domain) \((error as NSError).code)")
            }
        }
    }

    /// How much of the captions' letters are Latin, as a percentage (no words in the log): a language with its own writing
    /// (Hindi, Arabic, Thai…) captioned in Latin letters shows here, where the error rate alone can't say why.
    private static func latinShare(of texts: [String]) -> String {
        let letters = texts.joined().unicodeScalars.filter { $0.properties.isAlphabetic }
        guard !letters.isEmpty else { return "-" }
        let latin = letters.filter { $0.value < 0x250 || (0x1E00...0x1EFF).contains($0.value) }.count
        return "\(latin * 100 / letters.count)%"
    }

    /// The recordings leave the iPhone after the last run: their terms allow them only for it.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CUE_SPONTANEOUS_CLEANUP"] != nil))
    func theRecordingsAreTakenAway() throws {
        // By a path without the folder's trailing slash: a copy of a lone file to "SpokenEval" leaves a file of that name, which
        // `fileExists` at "SpokenEval/" doesn't see (18/12/2026).
        let path = URL.documentsDirectory.appending(path: "SpokenEval").path(percentEncoded: false)
        if FileManager.default.fileExists(atPath: path) { try FileManager.default.removeItem(atPath: path) }
        #expect(!FileManager.default.fileExists(atPath: path))
    }
}
