//
//  VoiceFollowingJumpBackDeviceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The owner's move, again and again (18/12/2026, Release on their iPhone, pt-BR): reading the script, they stop in the second part and
/// take the text back to the top (⤒ or a finger), and read from the top. About one time in twenty the text went to the top and then
/// jumped back to where they had stopped; about one in twenty it stuttered. Real recognition on this device (`PrompterSpeechRig`):
/// each try reads to the middle of the script, waits a moment (none, a breath, half a second, a second), jumps to the top and reads the
/// opening again, and counts the moments the text ran back toward the old place (`jumped back`) or moved backwards while they read
/// forward (`stuttered`). One line a try and one a case: `JUMPBACK <language> <device> <jump> · …`.
///
/// A try counts only when the text followed the first reading to near the middle (`valid`); one whose reading of the opening never
/// brought the text along is `lost` (the text didn't find the voice again), a failure too. A case starts no try after `budget`
/// seconds, so it ends inside the 300 s a test has. Too few valid tries: NOT VALIDATED.
///
/// `CUE_SPEECH_LANGUAGES` picks the languages (pt-BR and en-US first), `CUE_JUMP_TRIES` the tries a case (8), `CUE_JUMP_CUTOFF=off`
/// measures without leaving out what was said before the jump (`HeardTranscript`), and `CUE_SPEECH_TRACE` prints every result.
@MainActor
@Suite(
    "Voice Following stays at the top after ⤒ or a finger takes it there",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
struct VoiceFollowingJumpBackDeviceTests {
    enum Jump: String, CaseIterable, Sendable {
        case backToTheTop = "⤒"
        case finger
    }

    private static let pauses: [TimeInterval] = [0, 0.2, 0.5, 1, 0.1]

    private static var tries: Int { Int(ProcessInfo.processInfo.environment["CUE_JUMP_TRIES"] ?? "") ?? 8 }
    private static let budget: TimeInterval = 200
    private static var cutoff: String { ProcessInfo.processInfo.environment["CUE_JUMP_CUTOFF"] == "off" ? "cut off" : "cut on" }

    @Test(arguments: CueLanguage.allCases, Jump.allCases)
    func staysAtTheTop(in language: CueLanguage, jump: Jump) async throws {
        KeepScreenAwake.enable()
        // A language left out by CUE_SPEECH_LANGUAGES didn't run: cancelled, never counted as passed.
        guard SpeechSample.isPlayed(language) else { try Test.cancel("\(language.rawValue) not run (CUE_SPEECH_LANGUAGES)") }
        let sample = try SpeechSample.reading(of: language)
        let fixture: SpeechFixture
        do {
            fixture = try await PrompterSpeechRig.fixture(of: sample)
        } catch let reason as SpeechUnavailableReason {
            try notValidated(language, reason.message)
        }
        let rig = PrompterSpeechRig(sample: sample, fixture: fixture)
        defer { rig.tearDown() }
        if let reason = try await rig.open() { try notValidated(language, reason) }
        let viewModel = rig.viewModel
        let header = "JUMPBACK \(language.rawValue) \(PrompterSpeechRig.device) \(await PrompterSpeechRig.recognizer(for: language)) \(sample.label) \(jump.rawValue) \(Self.cutoff)"
        await viewModel.recordButtonTapped()
        let count = rig.wordCount
        let middle = max(6, count * 3 / 5)
        let opening = max(4, count / 3)
        var jumpedBack: [String] = []
        var stuttered: [String] = []
        var lost: [String] = []
        var (ran, valid) = (0, 0)
        var worstLate: TimeInterval = 0
        var lostInShortWindow = 0
        let began = PrompterSpeechRig.uptime

        for attempt in 0..<Self.tries where PrompterSpeechRig.uptime - began < Self.budget {
            ran += 1
            let pause = Self.pauses[attempt % Self.pauses.count]
            viewModel.rewind()
            try await Task.sleep(for: .milliseconds(600))
            // Reading to the middle; `pause` after its last word, the jump.
            let toTheMiddle = try rig.slice(from: 0, to: middle, tail: 2)
            let lastWord = toTheMiddle.wordEnds[rig.audio(middle) - 1]
            let before = try await rig.watch(toTheMiddle, at: lastWord + pause) {
                try await self.jump(jump, rig)
            }
            let stopped = before.filter { $0.time < lastWord + pause }.last?.heard ?? 0
            let afterJump = before.filter { $0.time >= lastWord + pause + 0.25 }
            // The opening again.
            // 4 s of quiet after it: the old recognizer (dictation) can show a short reading 3 s late (tr-TR, iPhone 15 Pro), and a
            // late text isn't a lost one.
            let again = try rig.slice(from: 0, to: opening, tail: Self.quietAfter)
            let reading = try await rig.watch(again)
            var problems: [String] = []
            if let back = afterJump.first(where: { $0.heard > 3 }) {
                problems.append(String(format: "jumped back to word %d %.2f s after the jump, before reading", back.heard, back.time - lastWord - pause))
            }
            for moment in reading {
                let said = (0..<opening).filter { again.wordEnds[rig.audio($0 + 1) - 1] <= moment.time }.count
                if moment.heard > said + 3 {
                    problems.append(String(format: "jumped back to word %d while word %d was said (%.2f s)", moment.heard, said, moment.time))
                    break
                }
            }
            let backwards = zip(reading, reading.dropFirst()).filter { $1.offset < $0.offset - 2 }
            // Followed to near the middle before the jump, or the try says nothing about the jump.
            let isValid = stopped >= middle - 4
            let relocked = (reading.last?.heard ?? 0) >= opening - 3
            let ends = (0..<opening).map { again.wordEnds[rig.audio($0 + 1) - 1] }
            let late = PrompterSpeechRig.lateness(reading, first: 0, ends: ends)
            // What the 1.5 s of quiet (plus the 0.3 s the watch adds) this suite used to wait would have said.
            let foundInShortWindow = PrompterSpeechRig.heard(reading, within: 1.8, after: ends.last ?? 0) >= opening - 3
            if isValid { valid += 1 }
            let line = "\(header) · try \(attempt + 1) · pause \(pause) s · stopped at word \(stopped) of \(count)"
                + " · read again to \(reading.last?.heard ?? 0) of \(opening) · \(late.text) · in 1.5 s \(foundInShortWindow ? "found" : "NOT FOUND")"
                + (problems.isEmpty ? "" : " · " + problems.joined(separator: " · "))
                + (backwards.isEmpty ? "" : " · moved backwards \(backwards.count)× (most \(Int(backwards.map { $0.0.offset - $0.1.offset }.max() ?? 0)) pt)")
                + (isValid ? "" : " · not valid: the first reading wasn't followed")
                + (isValid && problems.isEmpty && !relocked ? " · LOST: the text never found the voice again" : "")
            print(line)
            guard isValid else { continue }
            if let most = late.most { worstLate = max(worstLate, most) }
            if !foundInShortWindow { lostInShortWindow += 1 }
            if !problems.isEmpty { jumpedBack.append(line) }
            if problems.isEmpty, !relocked { lost.append(line) }
            if !backwards.isEmpty { stuttered.append(line) }
        }
        await viewModel.disappear()
        print("\(header) · \(ran) tries · valid \(valid) · jumped back \(jumpedBack.count) · lost \(lost.count) · stuttered \(stuttered.count) · worst late \(String(format: "%.1f", worstLate)) s · not found in 1.5 s \(lostInShortWindow)")
        if valid < 3 { try notValidated(language, "\(valid) of \(ran) tries valid: the first reading wasn't followed") }
        #expect(jumpedBack.isEmpty, "\(jumpedBack.joined(separator: "\n"))")
        #expect(lost.isEmpty, "\(lost.joined(separator: "\n"))")
        #expect(stuttered.isEmpty, "\(stuttered.joined(separator: "\n"))")
    }

    /// Quiet after the reading again, long enough for a late recognizer to show it.
    private static let quietAfter: TimeInterval = 4

    private func jump(_ jump: Jump, _ rig: PrompterSpeechRig) async throws {
        switch jump {
        case .backToTheTop:
            rig.viewModel.rewind()
        case .finger:
            try await rig.drag(toWord: 0)
            rig.viewModel.dragEnded()
        }
    }

    private func notValidated(_ language: CueLanguage, _ reason: String) throws -> Never {
        print("JUMPBACK \(language.rawValue) \(PrompterSpeechRig.device): NOT VALIDATED · \(reason)")
        try Test.cancel("\(language.rawValue) not validated: \(reason)")
    }
}
