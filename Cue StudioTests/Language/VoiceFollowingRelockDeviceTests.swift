//
//  VoiceFollowingRelockDeviceTests.swift
//  Cue StudioTests
//

import AVFAudio
import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// During a take with Voice Following, the creator puts the text somewhere else and reads on: a finger drags it back while they
/// still talk, ⤒ takes it to the top, Pause and ▶, a finger drags it forward, and Selfie ⇄ Studio between takes. Each time the
/// text has to find the spoken word again by itself, without ▶ (only after Pause), never pulled back to where it was (owner,
/// 18/12/2026: proven on every iPhone, in every language Cue follows).
///
/// Real recognition on the device: the recording of the run's voice (`SpeechSample`) plays in real time through the app's own
/// audio path (`PlaybackCamera` in Selfie, `PlaybackAudioMeter` in Studio), and the actions call what the screen calls
/// (`drag(by:)` and `dragEnded()` for the finger, `rewind()` for ⤒, `togglePlay()`, `recordButtonTapped()`, `switchMode(to:)`).
/// After each action the creator reads on from the word now on the guide, a slice of the same recording. One line a cell:
/// `RELOCK <language> <device> <look> <recognizer> · <action> · …`. The text is laid out from the look's size and the screen's
/// width (characters a line), not drawn: the drawn layout is `PrompterResponsivenessUITests` on each device.
///
/// `CUE_PROMPTER_LOOK` picks the look (`firstUse`, the default: 22 points on an iPhone, 30 on an iPad; `smallest`; `largest`),
/// `CUE_SPEECH_LANGUAGES` the languages. A language this device can't follow is *not validated*, never passed.
@MainActor
@Suite(
    "Voice Following finds the voice again after the finger, ⤒, Pause and a mode switch",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
struct VoiceFollowingRelockDeviceTests {
    /// One action, measured.
    struct Cell {
        let action: String
        let from: Int
        let to: Int
        /// From the end of the first word read after the action to the tracker passing it.
        var relock: TimeInterval?
        /// Words behind what was said, after the relock.
        var behindMedian = 0
        var behindMost = 0
        var followed = 0.0
        var stayedPlaying = true
        var pulledBack = false
        var note = ""
        var limit: TimeInterval = 2.5
        var late = "late: -"
        /// Followed within 1.5 s of quiet after the last word (the window this suite used to watch).
        var followedShort = 0.0

        var passes: Bool {
            guard let relock else { return false }
            return stayedPlaying && !pulledBack && followed >= 0.8 && relock <= limit
        }

        var line: String {
            let relocked = relock.map { String(format: "%.2f s", $0) } ?? "never"
            return "\(action) · words \(from)–\(to) · relock \(relocked) · behind median \(behindMedian) most \(behindMost) words"
                + " · followed \(Int((followed * 100).rounded()))% (in 1.5 s \(Int((followedShort * 100).rounded()))%) · \(late) · playing \(stayedPlaying ? "yes" : "NO")"
                + " · pulled back \(pulledBack ? "YES" : "no")\(note.isEmpty ? "" : " · \(note)") · \(passes ? "PASS" : "FAIL")"
        }
    }

    @Test(arguments: CueLanguage.allCases)
    func findsTheVoiceAgain(in language: CueLanguage) async throws {
        KeepScreenAwake.enable()
        let samples = try SpeechSample.samples(of: language)
        // A language left out by CUE_SPEECH_LANGUAGES didn't run: cancelled, never counted as passed.
        guard !samples.isEmpty else { try Test.cancel("\(language.rawValue) not run (CUE_SPEECH_LANGUAGES)") }
        for sample in samples {
            try await run(sample)
        }
    }

    // MARK: - The take

    private func run(_ sample: SpeechSample) async throws {
        let language = sample.language
        let look = PrompterSpeechRig.Look.current
        let fixture: SpeechFixture
        do {
            fixture = try await PrompterSpeechRig.fixture(of: sample)
        } catch let reason as SpeechUnavailableReason {
            try notValidated(language, reason.message)
        }
        let rig = PrompterSpeechRig(sample: sample, fixture: fixture, look: look)
        defer { rig.tearDown() }
        if let reason = try await rig.open() { try notValidated(language, reason) }
        let viewModel = rig.viewModel
        let recognizer = await PrompterSpeechRig.recognizer(for: language)
        let header = "RELOCK \(language.rawValue) \(PrompterSpeechRig.device) \(look.rawValue) \(recognizer) \(sample.label)"
        let count = rig.wordCount
        if count != fixture.wordEnds.count {
            print("\(header) · the prompter counts \(count) words, the recording \(fixture.wordEnds.count): mapped in proportion")
        }
        let part = max(4, count / 3)
        var cells: [Cell] = []

        await viewModel.recordButtonTapped()
        guard viewModel.isRecording else {
            await viewModel.disappear()
            Issue.record("\(header): the take didn't start")
            return
        }
        // 1. The take starts at the top: the baseline.
        var start = try await read(rig, "start", from: 0, to: part, expectsPlaying: true)
        start.limit = 2.5
        cells.append(start)
        let limit = max(2.5, (start.relock ?? 0) + 1)
        // 2. Reading on, a finger drags the text back while the creator still talks; let go, they read from the guide.
        cells.append(try await fingerBack(rig, from: part, count: count, limit: limit))
        // 3. ⤒, and the opening again.
        viewModel.rewind()
        var top = try await read(rig, "back to the top", from: 0, to: part, expectsPlaying: true)
        top.limit = limit
        cells.append(top)
        // 4. Pause, talk to the still text (the card asks for ▶), ▶, and read on from the guide.
        cells.append(try await pauseAndPlay(rig, count: count, limit: limit))
        // 5. A finger drags the text forward; they read from there.
        cells.append(try await fingerForward(rig, count: count, limit: limit))
        // 6. Selfie ⇄ Studio, which only switches between takes.
        cells += try await switchModes(rig, count: count, limit: limit)
        await viewModel.disappear()

        for cell in cells {
            print("\(header) · \(cell.line)")
            #expect(cell.passes, "\(header) · \(cell.line)")
        }
    }

    private func fingerBack(_ rig: PrompterSpeechRig, from first: Int, count: Int, limit: TimeInterval) async throws -> Cell {
        let viewModel = rig.viewModel
        let talking = try rig.slice(from: first, to: min(count, first + max(4, count / 3)))
        let (start, playback) = rig.play(talking)
        while PrompterSpeechRig.uptime < start + talking.speechOnset + 1.2 { try await Task.sleep(for: .milliseconds(10)) }
        let guide = viewModel.wordOnTheGuide() ?? first
        let target = max(0, guide - max(4, count / 4))
        try await rig.drag(toWord: target)
        // The finger rests on the text while the voice goes on: nothing may move it.
        let held = viewModel.engine.offset
        var drift = 0.0
        while !playback.isFinished {
            drift = max(drift, abs(viewModel.engine.offset - held))
            try await Task.sleep(for: .milliseconds(10))
        }
        viewModel.dragEnded()
        let resume = viewModel.wordOnTheGuide() ?? target
        var cell = try await read(rig, "finger back", from: resume, to: min(count, resume + max(4, count / 3)), expectsPlaying: true)
        cell.limit = limit
        cell.note = "under the finger \(drift < 0.5 ? "still" : String(format: "MOVED %.0f pt", drift))"
        if drift >= 0.5 { cell.pulledBack = true }
        return cell
    }

    private func fingerForward(_ rig: PrompterSpeechRig, count: Int, limit: TimeInterval) async throws -> Cell {
        let viewModel = rig.viewModel
        let guide = viewModel.wordOnTheGuide() ?? 0
        let target = min(max(0, count - 4), guide + max(4, count / 4))
        try await rig.drag(toWord: target)
        try await Task.sleep(for: .milliseconds(300))
        viewModel.dragEnded()
        let resume = viewModel.wordOnTheGuide() ?? target
        var cell = try await read(rig, "finger forward", from: resume, to: count, expectsPlaying: true)
        cell.limit = limit
        return cell
    }

    private func pauseAndPlay(_ rig: PrompterSpeechRig, count: Int, limit: TimeInterval) async throws -> Cell {
        let viewModel = rig.viewModel
        viewModel.togglePlay()
        let paused = viewModel.wordOnTheGuide() ?? 0
        let still = viewModel.engine.offset
        let spoken = try rig.slice(from: paused, to: min(count, paused + 6))
        let moments = try await rig.watch(spoken)
        let moved = moments.contains { abs($0.offset - still) > 0.5 }
        let asked = moments.contains(where: \.hint)
        viewModel.togglePlay()
        let resume = viewModel.wordOnTheGuide() ?? paused
        var cell = try await read(rig, "pause, then ▶", from: resume, to: min(count, resume + max(4, count / 3)), expectsPlaying: true)
        cell.limit = limit
        cell.note = "paused: text \(moved ? "MOVED" : "still"), card \(asked ? "asked for ▶" : "DIDN'T ASK for ▶")"
        if moved || !asked { cell.pulledBack = true }
        return cell
    }

    /// Switching happens between takes (`switchMode` refuses during one): stop, Studio (its ▶ starts the practice: there is no take to
    /// start there), read; Selfie, Record, read.
    private func switchModes(_ rig: PrompterSpeechRig, count: Int, limit: TimeInterval) async throws -> [Cell] {
        let viewModel = rig.viewModel
        await viewModel.stopRecording(openReview: false)
        await viewModel.switchMode(to: .studio)
        _ = try await PrompterSpeechRig.waitUntil(timeout: 30) { viewModel.followsSpeech }
        rig.layOut()
        if !viewModel.isPlaying { viewModel.togglePlay() }
        let studioStart = viewModel.wordOnTheGuide() ?? 0
        var studio = try await read(rig, "Studio (practice ▶)", from: studioStart, to: min(count, studioStart + max(4, count / 3)), expectsPlaying: true)
        studio.limit = limit
        await viewModel.switchMode(to: .selfie)
        _ = try await PrompterSpeechRig.waitUntil(timeout: 30) { viewModel.followsSpeech }
        rig.layOut()
        let placeBeforeRecord = viewModel.wordOnTheGuide() ?? 0
        await viewModel.recordButtonTapped()
        let selfieStart = viewModel.wordOnTheGuide() ?? 0
        var selfie = try await read(rig, "back to Selfie, Record", from: selfieStart, to: min(count, selfieStart + max(4, count / 3)), expectsPlaying: true)
        selfie.limit = limit
        // Where Selfie had the text and where Record put it: a take starts where the creator left the text (or, after a rehearsal, where
        // it began); the line says which, so a start away from the top can be read against that rule.
        selfie.note = "Selfie at word \(placeBeforeRecord), Record from \(selfieStart)" + (viewModel.isRecording ? "" : " · the take didn't start")
        await viewModel.stopRecording(openReview: false)
        return [studio, selfie]
    }

    // MARK: - Reading

    /// The creator reads words `first`..<`end` (the prompter's count) while the text is watched.
    private func read(_ rig: PrompterSpeechRig, _ action: String, from first: Int, to end: Int, expectsPlaying: Bool) async throws -> Cell {
        let count = rig.viewModel.currentWords()?.count ?? 0
        let end = max(min(end, count), min(count, first + 1))
        // 4 s of quiet after the words: a step the text follows 3 s late (dictation) is late, not lost; the relock time says how late.
        let slice = try rig.slice(from: first, to: end, tail: 4)
        let startOffset = rig.viewModel.engine.offset
        let moments = try await rig.watch(slice)
        var cell = Cell(action: action, from: first, to: end)
        guard !moments.isEmpty else { return cell }
        func ended(_ word: Int) -> TimeInterval { slice.wordEnds[min(slice.wordEnds.count - 1, rig.audio(word))] }
        let firstEnd = ended(first)
        if let relocked = moments.first(where: { $0.heard > first }) {
            cell.relock = max(0, relocked.time - firstEnd)
            var behind: [Int] = []
            for moment in moments where moment.time >= relocked.time {
                let said = (first..<end).filter { ended($0) <= moment.time }.count + first
                behind.append(max(0, said - moment.heard))
            }
            behind.sort()
            cell.behindMedian = behind.isEmpty ? 0 : behind[behind.count / 2]
            cell.behindMost = behind.last ?? 0
        }
        let reached = moments.last?.heard ?? first
        cell.followed = Double(max(0, min(reached, end) - first)) / Double(max(1, end - first))
        let ends = (first..<end).map(ended)
        cell.late = PrompterSpeechRig.lateness(moments, first: first, ends: ends).text
        let reachedShort = PrompterSpeechRig.heard(moments, within: 1.8, after: ends.last ?? 0)
        cell.followedShort = Double(max(0, min(reachedShort, end) - first)) / Double(max(1, end - first))
        // The text stops at the script's end: playing is asked of it only until then.
        let endOffset = rig.viewModel.engine.endOffset
        cell.stayedPlaying = moments.filter { $0.heard < count && $0.offset < endOffset - 1 }.allSatisfy { $0.playing == expectsPlaying }
        cell.pulledBack = moments.contains { $0.offset < startOffset - rig.viewModel.lineHeight / 2 }
        return cell
    }

    private func notValidated(_ language: CueLanguage, _ reason: String) throws -> Never {
        print("RELOCK \(language.rawValue) \(PrompterSpeechRig.device) \(PrompterSpeechRig.Look.current.rawValue): NOT VALIDATED · \(reason)")
        try Test.cancel("\(language.rawValue) not validated: \(reason)")
    }

}
