//
//  SpokenLanguageReplayTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What the identifier decides for 1,408 takes of people on the iPhone 15 Pro (`spoken-language-scores.json`), from the scores each
/// language's recognizer gave them there: any change to `SpokenLanguageJudge` is measured on every language and iPhone setting at
/// once, without an iPhone. Each line of the table: right, asked, kept the iPhone's language without asking, wrong.
@MainActor
@Suite("SpokenLanguageReplay")
struct SpokenLanguageReplayTests {
    private struct Fixture: Decodable {
        let takes: [Take]
    }

    private struct Take: Decodable {
        let source: String
        let clip: String
        let spoken: CueLanguage
        let setting: String
        let candidates: [CueLanguage]
        let scores: [String: Heard]
    }

    private struct Heard: Decodable {
        let confidence: Double
        let words: Int
        let writtenIn: CueLanguage?
    }

    private enum Verdict { case right, asked, kept, wrong }

    @Test func peopleAreCaptionedInTheirLanguageOrAsked() async throws {
        let url = try TestBundle.url("spoken-language-scores", "json")
        let takes = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)).takes
        #expect(takes.count == 1_408)
        var table: [String: [Verdict: Int]] = [:]
        var unasked: [String] = []
        var askedInTheirOwn = 0
        for take in takes {
            let verdict = try await verdict(of: take)
            table["\(take.spoken.rawValue) \(take.setting)", default: [:]][verdict, default: 0] += 1
            if verdict == .kept || verdict == .wrong { unasked.append("\(take.clip) \(take.setting)") }
            if verdict == .asked, take.candidates.first?.base == take.spoken.base { askedInTheirOwn += 1 }
        }
        for (row, counts) in table.sorted(by: { $0.key < $1.key }) {
            print("REPLAY \(row): \(counts[.right] ?? 0)/\(counts[.asked] ?? 0)/\(counts[.kept] ?? 0)/\(counts[.wrong] ?? 0)")
        }
        print("REPLAY captioned in another language without asking: \(unasked.count) · \(unasked.joined(separator: ", "))")
        print("REPLAY asked, speaking the iPhone's first language: \(askedInTheirOwn)")
        // A change to the rules writes here what it does to them.
        // 18/12/2026: 49 and 27 before `SpokenLanguageJudge.keptLimit`. Left: a Dutch "hi" English hears as well as an
        // English one (0.91, two words), a Swedish take English understood at 0.89, and an English one Portuguese wrote at 0.97.
        #expect(unasked.count == 5, "\(unasked)")
        #expect(askedInTheirOwn == 25)
    }

    private func verdict(of take: Take) async throws -> Verdict {
        var scores: [CueLanguage: SpokenLanguageScore] = [:]
        for (code, heard) in take.scores {
            let language = try #require(CueLanguage(rawValue: code))
            scores[language] = SpokenLanguageScore(
                confidence: heard.confidence, words: heard.words, writtenIn: heard.writtenIn,
                engine: FakeSpokenLanguageListener.dictated.contains(language) ? .dictation : .transcriber
            )
        }
        let identifier = SpokenLanguageIdentifier(listener: FakeSpokenLanguageListener(scores))
        let first = try #require(take.candidates.first)
        switch try await identifier.hearing(URL(filePath: "/replay/\(take.clip)"), among: take.candidates, progress: nil).finding {
        case .notUnderstood: return .asked
        case .unsure: return first.base == take.spoken.base ? .right : .kept
        case .spoken(let language): return language.base == take.spoken.base ? .right : .wrong
        }
    }
}
