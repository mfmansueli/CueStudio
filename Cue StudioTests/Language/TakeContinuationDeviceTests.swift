//
//  TakeContinuationDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

/// A script recorded in parts with this device's own speech recognition: the system voice reads each part of `ContinuationData.portuguese`
/// through the camera's audio path, Stop comes right after its last word, and the next take must start at the next part's first word. The
/// four parts close with nearly the same sentence, so a place taken from what was heard alone would land in the wrong one.
///
/// Opt-in and on a device (the Simulator has no recognition): `CUE_DEVICE=<iPhone> scripts/test.sh device TakeContinuationDeviceTests`.
/// Nothing is recorded, and the takes, scripts and settings of the device aren't touched.
@MainActor
@Suite(
    "Take continuation on this device", .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_TAKE_CONTINUATION"] != nil)
)
struct TakeContinuationDeviceTests {
    /// How long after the last word the creator taps Stop: at once, and after a breath.
    @Test(arguments: [0.15, 1.2])
    func eachTakeStartsWhereTheLastOneStopped(tail: TimeInterval) async throws {
        KeepScreenAwake.enable()
        let script = ContinuationData.script()
        let parts = script.text.components(separatedBy: "\n\n")
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let takes = TakeLibraryService(repository: FakeTakeRepository())
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        let camera = PlaybackCamera()
        camera.givesClips = true
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: .selfie), library: library, takes: takes, preferences: preferences,
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(), camera: camera,
            audio: FakeAudioMeter(), microphones: FakeMicrophones(), speech: SpeechRecognitionManager(),
            languages: TestData.languages(defaults: defaults.defaults), remote: RemoteControlService(transport: FakeRemoteTransport()),
            toast: ToastService(), microphone: MicrophoneAccess(isDenied: { false })
        )
        await viewModel.appear()
        let words = ScriptWords(text: script.text, language: script.language)
        var report: [String] = []
        // The first three parts: the fourth ends the script, and the take after it starts at the top.
        for (index, part) in parts.prefix(3).enumerated() {
            try await listening(viewModel)
            let expected = words.paragraphStarts[index + 1]
            let fixture = try await fixture(of: part, tail: tail)
            await viewModel.recordButtonTapped()
            let (start, playback) = camera.play(fixture)
            while !playback.isFinished || ProcessInfo.processInfo.systemUptime < start + fixture.duration { try await Task.sleep(for: .milliseconds(5)) }
            await viewModel.stopRecording()
            let reading = try #require(takes.takes.first?.reading)
            await viewModel.recordNextTake()
            let next = viewModel.layoutAnchor?.word ?? 0
            report.append("take \(index + 1): heard to \(words.word(at: reading.end)) of \(expected), next starts at \(next)")
            #expect(next == expected, "the take after part \(index + 1) starts at “\(ContinuationData.words(at: viewModel.layoutAnchor?.place, in: script))”")
            #expect(viewModel.placedText == .after(take: index + 1))
        }
        print("TAKE CONTINUATION stop after \(tail) s · \(report.joined(separator: " · "))")
        await viewModel.disappear()
    }

    private func listening(_ viewModel: PrompterViewModel) async throws {
        let deadline = ContinuousClock.now + .seconds(90)
        while !viewModel.followsSpeech, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        guard viewModel.followsSpeech else {
            try Test.cancel("pt-BR not validated: Voice Following didn't start (\(viewModel.speechUnavailable?.message ?? "no reason given"))")
        }
    }

    /// The system's Brazilian voice reading `text`, with a second of silence before it.
    private func fixture(of text: String, tail: TimeInterval) async throws -> SpeechFixture {
        let voice = try #require(AVSpeechSynthesisVoice(language: "pt-BR"), "no Brazilian voice on this device")
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let url = URL.temporaryDirectory.appending(path: "part-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        try await NarrationSpeechJob(url: url).run(utterance)
        let sample = SpeechSample(language: .portugueseBrazil, name: "part", script: text, voice: .synthetic, speaker: nil, note: nil, url: url)
        return try SpeechFixture.load(sample, lead: 1, tail: tail, timedWords: [])
    }
}
