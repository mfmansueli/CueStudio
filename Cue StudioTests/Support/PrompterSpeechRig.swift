//
//  PrompterSpeechRig.swift
//  Cue StudioTests
//

import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// The prompter as the app builds it, on this device's real speech recognition, with a recording for a microphone
/// (`PlaybackCamera` in Selfie, `PlaybackAudioMeter` in Studio): what the device suites that read a script to the prompter
/// share (`VoiceFollowingRelockDeviceTests`, `VoiceFollowingJumpBackDeviceTests`).
@MainActor
final class PrompterSpeechRig {
    enum Look: String {
        case firstUse, smallest, largest

        /// `CUE_PROMPTER_LOOK`: the first-use look by default (22 points on an iPhone, 30 on an iPad).
        static var current: Look { Look(rawValue: ProcessInfo.processInfo.environment["CUE_PROMPTER_LOOK"] ?? "") ?? .firstUse }
    }

    /// One moment of the prompter, as the creator would see it.
    struct Moment {
        let time: TimeInterval
        let heard: Int
        let offset: Double
        let playing: Bool
        let hint: Bool
        /// "Script finished · stopping in N": the N, nil while the line isn't shown.
        let countdown: Int?
        let recording: Bool
    }

    let viewModel: PrompterViewModel
    let camera = PlaybackCamera()
    let meter = PlaybackAudioMeter()
    let fixture: SpeechFixture
    let look: Look
    private let defaults = TestDefaults()

    static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Voice Following on, countdown off, the look's text size; a TikTok script unless `platform` says (TikTok's 1:00 goal asks before
    /// the take stops at the script's end).
    init(sample: SpeechSample, fixture: SpeechFixture, look: Look = .current, platform: Platform = .tiktok) {
        self.fixture = fixture
        self.look = look
        let script = TestData.script(text: sample.script, platform: platform)
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        preferences.prompter.scrollMode = .voice
        let regularWidth = PreferencesService.isRegularWidthDevice
        switch look {
        case .firstUse: break
        case .smallest: preferences.prompter.size = PrompterSettings.sizeRange(regularWidth: regularWidth).lowerBound
        case .largest: preferences.prompter.size = PrompterSettings.sizeRange(regularWidth: regularWidth).upperBound
        }
        viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: .selfie),
            library: library, takes: TakeLibraryService(repository: FakeTakeRepository()), preferences: preferences,
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(),
            camera: camera, audio: meter, microphones: FakeMicrophones(), speech: Self.recognition(),
            languages: TestData.languages(defaults: defaults.defaults),
            remote: RemoteControlService(transport: FakeRemoteTransport()), toast: ToastService()
        )
    }

    func tearDown() {
        defaults.tearDown()
    }

    /// Opened and listening; nil with the reason when Voice Following can't start here.
    func open() async throws -> String? {
        await viewModel.appear()
        guard try await Self.waitUntil(timeout: 90, { viewModel.followsSpeech }) else {
            await viewModel.disappear()
            return "Voice Following didn't start: \(viewModel.speechUnavailable?.message ?? "no reason given")"
        }
        layOut()
        return nil
    }

    var wordCount: Int { viewModel.currentWords()?.count ?? 0 }

    // MARK: - Speech

    private static var timedWords: [String: [TimedWord]] = [:]

    /// The recording cut into capture buffers, with when each word ends (heard once a recording, then kept).
    static func fixture(of sample: SpeechSample) async throws -> SpeechFixture {
        let words: [TimedWord]
        if let heard = timedWords[sample.name] {
            words = heard
        } else {
            words = try await CaptionTranscriber.transcript(in: sample.url, language: .language(sample.language), script: sample.script).words
            timedWords[sample.name] = words
        }
        return try SpeechFixture.load(sample, lead: 0.5, timedWords: words)
    }

    /// Word `word` of the prompter's count in the recording's (they differ only where the two tokenizers do).
    func audio(_ word: Int) -> Int {
        let recorded = fixture.wordEnds.count
        let count = wordCount
        guard count != recorded, count > 0 else { return min(word, recorded) }
        return min(recorded, Int((Double(word) * Double(recorded) / Double(count)).rounded()))
    }

    /// The creator reads words `first`..<`end` of the prompter's count.
    func slice(from first: Int, to end: Int, tail: TimeInterval = 1.5) throws -> SpeechFixture {
        try fixture.slice(from: audio(first), to: audio(end), tail: tail)
    }

    /// Plays into whichever microphone listens.
    func play(_ fixture: SpeechFixture) -> (start: TimeInterval, playback: AudioPlayback) {
        let camera = camera.tap
        let meter = meter.tap
        let playback = AudioPlayback(fixture) { buffer in
            camera.receive(buffer)
            meter.receive(buffer)
        }
        return (playback.start(), playback)
    }

    /// Plays `fixture` and samples the prompter until a moment after it ends; `at` runs once, that many seconds into it.
    /// A trace line on standard error (not buffered, so it survives the test process ending).
    static func trace(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    func watch(_ fixture: SpeechFixture, at moment: TimeInterval? = nil, _ action: (() async throws -> Void)? = nil) async throws -> [Moment] {
        let (start, playback) = play(fixture)
        var moments: [Moment] = []
        var acted = moment == nil
        let traces = ProcessInfo.processInfo.environment["CUE_SPEECH_TRACE"] != nil
        if traces {
            let ends = fixture.wordEnds.map { String(format: "%.2f", $0) }.joined(separator: " ")
            Self.trace(String(format: "CUE WATCH %.2f s of audio, words end at %@", fixture.duration, ends))
        }
        var lastHeard = -1
        while !playback.isFinished || Self.uptime < start + fixture.duration + 0.3 {
            if !acted, let moment, Self.uptime >= start + moment {
                acted = true
                try await action?()
            }
            moments.append(Moment(
                time: Self.uptime - start, heard: viewModel.speechTracker.position, offset: viewModel.engine.offset,
                playing: viewModel.isPlaying, hint: viewModel.showsPausedHint,
                countdown: viewModel.scriptEndSecondsLeft, recording: viewModel.isRecording
            ))
            if traces, viewModel.speechTracker.position != lastHeard {
                lastHeard = viewModel.speechTracker.position
                Self.trace(String(format: "CUE TRACKER %.2f s word %d", Self.uptime - start, lastHeard))
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        return moments
    }

    // MARK: - The finger

    /// A finger moving the text in small steps, the way a drag reports, until `word` is on the guide. It stays on the text.
    func drag(toWord word: Int) async throws {
        guard let words = viewModel.currentWords(),
              let target = words.offset(
                forWord: word, paragraphFrames: viewModel.paragraphFrames, lineHeight: viewModel.lineHeight, endOffset: viewModel.engine.endOffset
              ) else { return }
        let distance = viewModel.engine.offset - target
        for _ in 0..<8 {
            viewModel.drag(by: distance / 8)
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    // MARK: - Layout

    /// The text as this screen would lay it out: the look's size in the mode's window (68% of an iPhone, 52% of an iPad less its
    /// margins; Studio the whole width), about half a size per character, a CJK character two.
    func layOut() {
        guard let words = viewModel.currentWords() else { return }
        let screen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds.width ?? 393
        let width: Double = switch (viewModel.mode, PreferencesService.isRegularWidthDevice) {
        case (.studio, _): screen - 48
        case (_, true): screen * PrompterSettings.regularWidthReadingWidth - 80
        case (_, false): screen * PrompterSettings.defaultReadingWidth - 16
        }
        let characters = words.tokens.reduce(0) { total, token in
            total + 1 + token.unicodeScalars.reduce(0) { $0 + (Self.isWide($1) ? 2 : 1) }
        }
        let perLine = max(1, width / (viewModel.fontSize * 0.55))
        let height = (Double(characters) / perLine).rounded(.up) * viewModel.lineHeight
        viewModel.updateLayout(contentHeight: height)
        viewModel.updateParagraphFrame(0..<height, at: 0)
        viewModel.updateLayout(contentHeight: height)
    }

    private static func isWide(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isIdeographic || (0x3040...0x30FF).contains(scalar.value) || (0xAC00...0xD7AF).contains(scalar.value)
    }

    // MARK: - Device

    static func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) async throws -> Bool {
        let deadline = uptime + timeout
        while !condition() {
            guard uptime < deadline else { return false }
            try await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    static func recognizer(for language: CueLanguage) async -> String {
        switch await SpeechLocaleResolver().resolve(.language(language)) {
        case .success(let route):
            "\(route.engine) \(route.locale.identifier(.bcp47))"
                + (route.engine == .dictation && ScriptLanguageModel.isEnabled ? " +script model" : "")
        case .failure: "no recognizer"
        }
    }

    /// The prompter's recognizer; `CUE_JUMP_CUTOFF=off` without the cut at jumps (`HeardTranscript`), to measure it.
    private static func recognition() -> SpeechRecognitionManager {
        SpeechRecognitionManager(cutsAtJumps: ProcessInfo.processInfo.environment["CUE_JUMP_CUTOFF"] != "off")
    }

    /// The model, as `iPhone16,1`.
    static var device: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) } ?? "device"
    }
}
