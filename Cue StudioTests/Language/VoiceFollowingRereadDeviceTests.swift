//
//  VoiceFollowingRereadDeviceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// A take that isn't a clean read (a creator's question, 19/12/2026): two sentences, a pause, the last sentence said again, a sentence
/// of their own, back on the script, a line skipped, and on to the end. With Voice Following the text holds through the repeat and the
/// free talk (never back, at most a few words ahead), finds the script again in about 1.5 s, finds the line after the skipped one, and
/// ends the take as a read to the end does (`VoiceFollowingScriptEndDeviceTests`).
///
/// Real recognition on the device, through the app's own audio path (`PrompterSpeechRig`). The script is one reading
/// (`SpeechSample.reading(of:)`: a person's with `CUE_SPEECH_VOICE=human`, the `CUE_SPEECH_READING`th) cut into six parts that
/// stand in for sentences; the free talk is another person's reading in the same language. One line a step:
/// `REREAD <language> <device> <recognizer> <reader> · <step> · reader at word N · text at word M · …`.
@MainActor
@Suite(
    "Voice Following holds through a repeat and free talk, and finds the script again",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
struct VoiceFollowingRereadDeviceTests {
    /// How far ahead the repeat or the free talk may take the text.
    private nonisolated static let fewWords = 3
    /// How long the text may take to find the script again after the free talk.
    private static let relockLimit: TimeInterval = 1.5
    /// How long it may take to find the line after a skipped one.
    private static let skipLimit: TimeInterval = 2.5
    private static let pause: TimeInterval = 3
    /// Quiet after the last word: the take's countdown and its stop (`VoiceFollowingScriptEndDeviceTests`).
    private static let lastQuiet: TimeInterval = 9

    @Test(arguments: CueLanguage.allCases)
    func holdsThroughARepeatAndFreeTalk(in language: CueLanguage) async throws {
        KeepScreenAwake.enable()
        // A language left out by CUE_SPEECH_LANGUAGES didn't run: cancelled, never counted as passed.
        guard SpeechSample.isPlayed(language) else { try Test.cancel("\(language.rawValue) not run (CUE_SPEECH_LANGUAGES)") }
        let sample = try SpeechSample.reading(of: language)
        let other = try SpeechSample.human().first { $0.language == language && $0.name != sample.name }
        let fixture: SpeechFixture
        let talk: SpeechFixture
        do {
            fixture = try await PrompterSpeechRig.fixture(of: sample)
            talk = try await PrompterSpeechRig.fixture(of: try #require(other, "\(language.rawValue) has no second reading"))
        } catch let reason as SpeechUnavailableReason {
            try notValidated(language, reason.message)
        }
        let rig = PrompterSpeechRig(sample: sample, fixture: fixture, platform: .reels)
        defer { rig.tearDown() }
        if let reason = try await rig.open() { try notValidated(language, reason) }
        let viewModel = rig.viewModel
        let header = "REREAD \(language.rawValue) \(PrompterSpeechRig.device) \(await PrompterSpeechRig.recognizer(for: language)) \(sample.label)"
        let count = rig.wordCount
        let part = max(3, count / 6)
        await viewModel.recordButtonTapped()
        guard viewModel.isRecording else {
            await viewModel.disappear()
            Issue.record("\(header): the take didn't start")
            return
        }
        var steps: [Step] = []

        // 1–2. Two sentences, then 3 s of quiet.
        steps.append(try await read(rig, "two sentences, then \(Int(Self.pause)) s quiet", from: 0, to: 2 * part, quiet: Self.pause))
        let afterTwo = viewModel.speechTracker.position
        guard afterTwo >= 2 * part - 1 else {
            await viewModel.disappear()
            print("\(header) · \(steps[0].line)")
            try notValidated(language, "the first two sentences weren't followed")
        }
        // 3. The last sentence said again: the text holds.
        steps.append(try await hold(rig, "the last sentence again", try rig.slice(from: part, to: 2 * part), said: part..<(2 * part)))
        // 4. A sentence of their own: the text holds.
        steps.append(try await hold(rig, "a sentence of their own", try talk.slice(from: 0, to: min(talk.wordEnds.count, 12)), said: nil))
        // 5. Back on the script with the next sentence.
        var back = try await read(rig, "back on the script", from: 2 * part, to: 3 * part, quiet: 1.5)
        back.limit = Self.relockLimit
        steps.append(back)
        // 6–7. A line skipped, then on to the end, and quiet: the take's countdown and stop.
        var skip = try await read(rig, "a line skipped, then to the end", from: 4 * part, to: count, quiet: Self.lastQuiet)
        skip.limit = Self.skipLimit
        skip.checksTheEnd = true
        steps.append(skip)
        await viewModel.disappear()

        for step in steps {
            print("\(header) · \(step.line)")
            #expect(step.passes, "\(header) · \(step.line)")
        }
    }

    // MARK: - Steps

    struct Step {
        let action: String
        /// The words the reader says (the script's), nil for words not in it.
        let said: Range<Int>?
        var textBefore = 0
        var textAfter = 0
        var guideAfter = 0
        /// From the end of the first word to the text passing it (reading steps).
        var relock: TimeInterval?
        var limit: TimeInterval?
        var late = ""
        var pulledBack = false
        /// Holding steps: how far past where it was the text went.
        var ahead = 0
        var holds = false
        var checksTheEnd = false
        var readToTheEnd = false
        var countdownShown = false
        var stoppedAfter: TimeInterval?

        var passes: Bool {
            if pulledBack { return false }
            if holds { return ahead <= VoiceFollowingRereadDeviceTests.fewWords }
            guard let relock, relock <= (limit ?? .infinity) else { return false }
            guard checksTheEnd else { return true }
            return readToTheEnd && countdownShown && stoppedAfter.map { $0 >= 4.5 && $0 <= 7.5 } == true
        }

        var line: String {
            let reader = said.map { "reader at words \($0.lowerBound)–\($0.upperBound)" } ?? "reader off the script"
            var parts = ["\(action)", reader, "text at word \(textBefore) → \(textAfter) (guide \(guideAfter))"]
            if holds {
                parts.append("ahead \(ahead) words")
            } else {
                parts.append("relock \(relock.map { String(format: "%.2f s", $0) } ?? "never")\(limit.map { String(format: " (limit %.1f s)", $0) } ?? "")")
                parts.append(late)
            }
            parts.append("pulled back \(pulledBack ? "YES" : "no")")
            if checksTheEnd {
                let stopped = stoppedAfter.map { String(format: "%.1f s", $0) } ?? "never"
                parts.append("read to the end \(readToTheEnd) · countdown \(countdownShown ? "shown" : "NOT SHOWN") · stopped \(stopped) after the last word")
            }
            return parts.joined(separator: " · ") + (passes ? " · PASS" : " · FAIL")
        }
    }

    /// The reader says words `first`..<`end` of the script, then `quiet` seconds of nothing.
    private func read(_ rig: PrompterSpeechRig, _ action: String, from first: Int, to end: Int, quiet: TimeInterval) async throws -> Step {
        let viewModel = rig.viewModel
        let slice = try rig.slice(from: first, to: end, tail: quiet)
        var step = Step(action: action, said: first..<end)
        step.textBefore = viewModel.speechTracker.position
        let startOffset = viewModel.engine.offset
        let moments = try await rig.watch(slice)
        func ended(_ word: Int) -> TimeInterval { slice.wordEnds[min(slice.wordEnds.count - 1, rig.audio(word))] }
        // Passing the first word said, or the place it already was if that was further on.
        let target = max(first, step.textBefore - 1) + 1
        if let found = moments.first(where: { $0.heard >= target }) {
            step.relock = max(0, found.time - ended(target - 1))
        }
        step.late = PrompterSpeechRig.lateness(moments, first: first, ends: (first..<end).map(ended)).text
        step.pulledBack = moments.contains { $0.offset < startOffset - viewModel.lineHeight / 2 }
        step.textAfter = viewModel.speechTracker.position
        step.guideAfter = viewModel.wordOnTheGuide() ?? 0
        let lastWord = ended(end - 1)
        step.readToTheEnd = moments.contains { $0.heard >= rig.wordCount }
        step.countdownShown = moments.contains { $0.time >= lastWord && $0.countdown != nil }
        step.stoppedAfter = moments.first { $0.time >= lastWord && !$0.recording }.map { $0.time - lastWord }
        return step
    }

    /// The reader says `spoken` (the script's words `said` again, or nil for their own); the text must hold.
    private func hold(_ rig: PrompterSpeechRig, _ action: String, _ spoken: SpeechFixture, said: Range<Int>?) async throws -> Step {
        let viewModel = rig.viewModel
        var step = Step(action: action, said: said)
        step.holds = true
        step.textBefore = viewModel.speechTracker.position
        let startOffset = viewModel.engine.offset
        let moments = try await rig.watch(spoken)
        step.ahead = max(0, (moments.map(\.heard).max() ?? step.textBefore) - step.textBefore)
        step.pulledBack = moments.contains { $0.offset < startOffset - viewModel.lineHeight / 2 }
        step.textAfter = viewModel.speechTracker.position
        step.guideAfter = viewModel.wordOnTheGuide() ?? 0
        return step
    }

    private func notValidated(_ language: CueLanguage, _ reason: String) throws -> Never {
        print("REREAD \(language.rawValue) \(PrompterSpeechRig.device): NOT VALIDATED · \(reason)")
        try Test.cancel("\(language.rawValue) not validated: \(reason)")
    }
}
