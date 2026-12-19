//
//  VoiceFollowingScriptEndDeviceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// "Stop when script ends" on this device's real speech recognition and voice gate (`PrompterSpeechRig`: the recording goes straight
/// into the camera's audio, no microphone). One take, Voice Following, a Reels script (no length goal to ask about first):
/// 1. the script read to its end, then ~10 s more of talk that isn't in it (the system voice in another language): the take goes on
///    and the line never counts down past 4;
/// 2. quiet: the line comes ("Script finished · stopping in 5");
/// 3. talk again for 3 s during the countdown: the line goes and the take goes on;
/// 4. quiet again: the line starts over at 5, and the take stops about 5 s after the last voice.
/// One line a language: `SCRIPTEND <language> <device> <recognizer> · …`. `CUE_SPEECH_LANGUAGES` picks the languages (pt-BR, en-US).
@MainActor
@Suite(
    "Stop when script ends waits for the creator to finish speaking",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
struct VoiceFollowingScriptEndDeviceTests {
    private static let talkPast: TimeInterval = 10
    private static let firstQuiet: TimeInterval = 2.5
    private static let talkAgain: TimeInterval = 3
    private static let lastQuiet: TimeInterval = 9

    @Test(arguments: CueLanguage.allCases)
    func waitsForTheCreatorToFinish(in language: CueLanguage) async throws {
        KeepScreenAwake.enable()
        // A language left out by CUE_SPEECH_LANGUAGES didn't run: cancelled, never counted as passed.
        guard SpeechSample.isPlayed(language) else { try Test.cancel("\(language.rawValue) not run (CUE_SPEECH_LANGUAGES)") }
        let sample = try SpeechSample.reading(of: language)
        let other = try SpeechSample.synthetic(of: language.rawValue.hasPrefix("en") ? .spanish : .english)
        let fixture: SpeechFixture
        let talk: SpeechFixture
        do {
            fixture = try await PrompterSpeechRig.fixture(of: sample)
            talk = try SpeechFixture.load(other, lead: 0, tail: 0, timedWords: [])
        } catch let reason as SpeechUnavailableReason {
            try notValidated(language, reason.message)
        }
        let rig = PrompterSpeechRig(sample: sample, fixture: fixture, platform: .reels)
        defer { rig.tearDown() }
        if let reason = try await rig.open() { try notValidated(language, reason) }
        let viewModel = rig.viewModel
        let header = "SCRIPTEND \(language.rawValue) \(PrompterSpeechRig.device) \(await PrompterSpeechRig.recognizer(for: language)) \(sample.label)"
        await viewModel.recordButtonTapped()
        let count = rig.wordCount

        // One feed: the script, talk past it, quiet, talk, quiet.
        let script = try rig.slice(from: 0, to: count, tail: 0.2)
        let bufferDuration = script.bufferDuration
        func talking(_ seconds: TimeInterval) -> [SpeechFixture.SendableBuffer] {
            let wanted = Int(seconds / bufferDuration)
            let skip = Int(max(0, talk.speechOnset - 0.05) / bufferDuration)
            let spoken = Array(talk.buffers.dropFirst(skip))
            return (0..<wanted).map { spoken[$0 % spoken.count] }
        }
        let scriptEnd = script.wordEnds[rig.audio(count) - 1]
        let talkStart = script.duration
        let quietStart = talkStart + Self.talkPast
        let againStart = quietStart + Self.firstQuiet
        let lastQuietStart = againStart + Self.talkAgain
        let feed = SpeechFixture(
            language: language, script: sample.script,
            buffers: script.buffers + talking(Self.talkPast) + (try SpeechFixture.silence(Self.firstQuiet))
                + talking(Self.talkAgain) + (try SpeechFixture.silence(Self.lastQuiet)),
            speechOnset: script.speechOnset, wordEnds: script.wordEnds, lead: script.lead
        )
        let moments = try await rig.watch(feed)
        await viewModel.disappear()

        let readToTheEnd = moments.contains { $0.heard >= count }
        let pastTheEnd = moments.filter { $0.time >= talkStart + 0.5 && $0.time < quietStart }
        let shownWhileTalking = pastTheEnd.filter { $0.countdown != nil }
        let lowestWhileTalking = pastTheEnd.compactMap(\.countdown).min()
        let stoppedWhileTalking = pastTheEnd.contains { !$0.recording }
        let firstQuietLine = moments.first { $0.time >= quietStart && $0.time < againStart && $0.countdown != nil }
        let talkingAgain = moments.filter { $0.time >= againStart + 0.5 && $0.time < lastQuietStart }
        let heldAgain = talkingAgain.contains { $0.countdown == nil } && !talkingAgain.contains { !$0.recording }
        let lastLine = moments.first { $0.time >= lastQuietStart && $0.countdown != nil }
        let stop = moments.first { $0.time >= lastQuietStart && !$0.recording }
        let stopAfter = stop.map { $0.time - lastQuietStart }

        print("\(header) · script ended at \(Self.seconds(scriptEnd)) · read to the end \(readToTheEnd)"
            + " · talking past it: line shown \(shownWhileTalking.count) of \(pastTheEnd.count) moments, lowest \(lowestWhileTalking.map(String.init) ?? "-")"
            + ", stopped \(stoppedWhileTalking)"
            + " · quiet: line after \(firstQuietLine.map { Self.seconds($0.time - quietStart) } ?? "never")"
            + " · talking again: held \(heldAgain)"
            + " · quiet again: line from \(lastLine?.countdown.map(String.init) ?? "-") after \(lastLine.map { Self.seconds($0.time - lastQuietStart) } ?? "never")"
            + " · stopped \(stopAfter.map(Self.seconds) ?? "never") after the last voice")
        guard readToTheEnd else { try notValidated(language, "the reading wasn't followed to the script's end") }
        #expect(!stoppedWhileTalking, "the take stopped while the creator kept talking")
        #expect((lowestWhileTalking ?? 5) >= 4, "the countdown ran while the creator kept talking")
        #expect(firstQuietLine != nil, "no countdown once the creator went quiet")
        #expect(heldAgain, "talking during the countdown didn't hold it")
        #expect(lastLine?.countdown == 5, "the countdown didn't start over at 5")
        #expect(stopAfter.map { $0 >= 4.5 && $0 <= 7.5 } == true, "the take didn't stop about 5 s after the last voice")
    }

    private static func seconds(_ value: TimeInterval) -> String { String(format: "%.2f s", value) }

    private func notValidated(_ language: CueLanguage, _ reason: String) throws -> Never {
        print("SCRIPTEND \(language.rawValue) \(PrompterSpeechRig.device): NOT VALIDATED · \(reason)")
        try Test.cancel("\(language.rawValue) not validated: \(reason)")
    }
}
