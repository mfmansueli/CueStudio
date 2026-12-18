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
    enum Look: String {
        case firstUse, smallest, largest

        static var current: Look { Look(rawValue: ProcessInfo.processInfo.environment["CUE_PROMPTER_LOOK"] ?? "") ?? .firstUse }
    }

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

        var passes: Bool {
            guard let relock else { return false }
            return stayedPlaying && !pulledBack && followed >= 0.8 && relock <= limit
        }

        var line: String {
            let relocked = relock.map { String(format: "%.2f s", $0) } ?? "never"
            return "\(action) · words \(from)–\(to) · relock \(relocked) · behind median \(behindMedian) most \(behindMost) words"
                + " · followed \(Int((followed * 100).rounded()))% · playing \(stayedPlaying ? "yes" : "NO")"
                + " · pulled back \(pulledBack ? "YES" : "no")\(note.isEmpty ? "" : " · \(note)") · \(passes ? "PASS" : "FAIL")"
        }
    }

    private struct Moment {
        let time: TimeInterval
        let heard: Int
        let offset: Double
        let playing: Bool
        let hint: Bool
    }

    private struct Take {
        let viewModel: PrompterViewModel
        let camera: PlaybackCamera
        let meter: PlaybackAudioMeter
        let defaults: TestDefaults
        let fixture: SpeechFixture
        let look: Look
    }

    private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }

    @Test(arguments: CueLanguage.allCases)
    func findsTheVoiceAgain(in language: CueLanguage) async throws {
        KeepScreenAwake.enable()
        for sample in try SpeechSample.samples(of: language) {
            try await run(sample)
        }
    }

    // MARK: - The take

    private func run(_ sample: SpeechSample) async throws {
        let language = sample.language
        let look = Look.current
        let fixture: SpeechFixture
        do {
            fixture = try await makeFixture(sample)
        } catch let reason as SpeechUnavailableReason {
            try notValidated(language, reason.message)
        }
        let take = makeTake(sample, fixture: fixture, look: look)
        defer { take.defaults.tearDown() }
        let viewModel = take.viewModel
        await viewModel.appear()
        guard try await waitUntil(timeout: 90, { viewModel.followsSpeech }) else {
            await viewModel.disappear()
            try notValidated(language, "Voice Following didn't start: \(viewModel.speechUnavailable?.message ?? "no reason given")")
        }
        layOut(take)
        let header = "RELOCK \(language.rawValue) \(Self.device) \(look.rawValue) \(await Self.recognizer(for: language)) \(sample.label)"
        let count = viewModel.currentWords()?.count ?? 0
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
        var start = try await read(take, "start", from: 0, to: part, expectsPlaying: true)
        start.limit = 2.5
        cells.append(start)
        let limit = max(2.5, (start.relock ?? 0) + 1)
        // 2. Reading on, a finger drags the text back while the creator still talks; let go, they read from the guide.
        cells.append(try await fingerBack(take, from: part, count: count, limit: limit))
        // 3. ⤒, and the opening again.
        viewModel.rewind()
        var top = try await read(take, "back to the top", from: 0, to: part, expectsPlaying: true)
        top.limit = limit
        cells.append(top)
        // 4. Pause, talk to the still text (the card asks for ▶), ▶, and read on from the guide.
        cells.append(try await pauseAndPlay(take, count: count, limit: limit))
        // 5. A finger drags the text forward; they read from there.
        cells.append(try await fingerForward(take, count: count, limit: limit))
        // 6. Selfie ⇄ Studio, which only switches between takes.
        cells += try await switchModes(take, count: count, limit: limit)
        await viewModel.disappear()

        for cell in cells {
            print("\(header) · \(cell.line)")
            #expect(cell.passes, "\(header) · \(cell.line)")
        }
    }

    private func fingerBack(_ take: Take, from first: Int, count: Int, limit: TimeInterval) async throws -> Cell {
        let viewModel = take.viewModel
        let talking = try take.fixture.slice(from: audio(first, take, count), to: audio(min(count, first + max(4, count / 3)), take, count))
        let (start, playback) = play(talking, in: take)
        while uptime < start + talking.speechOnset + 1.2 { try await Task.sleep(for: .milliseconds(10)) }
        let guide = viewModel.wordOnTheGuide() ?? first
        let target = max(0, guide - max(4, count / 4))
        try await drag(take, toWord: target)
        // The finger rests on the text while the voice goes on: nothing may move it.
        let held = viewModel.engine.offset
        var drift = 0.0
        while !playback.isFinished {
            drift = max(drift, abs(viewModel.engine.offset - held))
            try await Task.sleep(for: .milliseconds(10))
        }
        viewModel.dragEnded()
        let resume = viewModel.wordOnTheGuide() ?? target
        var cell = try await read(take, "finger back", from: resume, to: min(count, resume + max(4, count / 3)), expectsPlaying: true)
        cell.limit = limit
        cell.note = "under the finger \(drift < 0.5 ? "still" : String(format: "MOVED %.0f pt", drift))"
        if drift >= 0.5 { cell.pulledBack = true }
        return cell
    }

    private func fingerForward(_ take: Take, count: Int, limit: TimeInterval) async throws -> Cell {
        let viewModel = take.viewModel
        let guide = viewModel.wordOnTheGuide() ?? 0
        let target = min(max(0, count - 4), guide + max(4, count / 4))
        try await drag(take, toWord: target)
        try await Task.sleep(for: .milliseconds(300))
        viewModel.dragEnded()
        let resume = viewModel.wordOnTheGuide() ?? target
        var cell = try await read(take, "finger forward", from: resume, to: count, expectsPlaying: true)
        cell.limit = limit
        return cell
    }

    private func pauseAndPlay(_ take: Take, count: Int, limit: TimeInterval) async throws -> Cell {
        let viewModel = take.viewModel
        viewModel.togglePlay()
        let paused = viewModel.wordOnTheGuide() ?? 0
        let still = viewModel.engine.offset
        let spoken = try take.fixture.slice(from: audio(paused, take, count), to: audio(min(count, paused + 6), take, count))
        let moments = try await watch(take, playing: spoken)
        let moved = moments.contains { abs($0.offset - still) > 0.5 }
        let asked = moments.contains(where: \.hint)
        viewModel.togglePlay()
        let resume = viewModel.wordOnTheGuide() ?? paused
        var cell = try await read(take, "pause, then ▶", from: resume, to: min(count, resume + max(4, count / 3)), expectsPlaying: true)
        cell.limit = limit
        cell.note = "paused: text \(moved ? "MOVED" : "still"), card \(asked ? "asked for ▶" : "DIDN'T ASK for ▶")"
        if moved || !asked { cell.pulledBack = true }
        return cell
    }

    /// Switching happens between takes (`switchMode` refuses during one): stop, Studio (its ▶ starts the practice: there is no take to
    /// start there), read; Selfie, Record, read.
    private func switchModes(_ take: Take, count: Int, limit: TimeInterval) async throws -> [Cell] {
        let viewModel = take.viewModel
        await viewModel.stopRecording(openReview: false)
        await viewModel.switchMode(to: .studio)
        _ = try await waitUntil(timeout: 30) { viewModel.followsSpeech }
        layOut(take)
        if !viewModel.isPlaying { viewModel.togglePlay() }
        let studioStart = viewModel.wordOnTheGuide() ?? 0
        var studio = try await read(take, "Studio (practice ▶)", from: studioStart, to: min(count, studioStart + max(4, count / 3)), expectsPlaying: true)
        studio.limit = limit
        await viewModel.switchMode(to: .selfie)
        _ = try await waitUntil(timeout: 30) { viewModel.followsSpeech }
        layOut(take)
        await viewModel.recordButtonTapped()
        let selfieStart = viewModel.wordOnTheGuide() ?? 0
        var selfie = try await read(take, "back to Selfie, Record", from: selfieStart, to: min(count, selfieStart + max(4, count / 3)), expectsPlaying: true)
        selfie.limit = limit
        if !viewModel.isRecording { selfie.note = "the take didn't start" }
        await viewModel.stopRecording(openReview: false)
        return [studio, selfie]
    }

    // MARK: - Reading

    /// The creator reads words `first`..<`end` (the prompter's count) while the text is watched.
    private func read(_ take: Take, _ action: String, from first: Int, to end: Int, expectsPlaying: Bool) async throws -> Cell {
        let count = take.viewModel.currentWords()?.count ?? 0
        let end = max(min(end, count), min(count, first + 1))
        let slice = try take.fixture.slice(from: audio(first, take, count), to: audio(end, take, count))
        let startOffset = take.viewModel.engine.offset
        let moments = try await watch(take, playing: slice)
        var cell = Cell(action: action, from: first, to: end)
        guard let begin = moments.first?.time else { return cell }
        let playStart = begin
        func ended(_ word: Int) -> TimeInterval { playStart + slice.wordEnds[min(slice.wordEnds.count - 1, audio(word, take, count))] }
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
        cell.stayedPlaying = moments.allSatisfy { $0.playing == expectsPlaying }
        cell.pulledBack = moments.contains { $0.offset < startOffset - take.viewModel.lineHeight / 2 }
        return cell
    }

    /// Plays `fixture` into whichever microphone listens and samples the prompter until a moment after it ends.
    private func watch(_ take: Take, playing fixture: SpeechFixture) async throws -> [Moment] {
        let (start, playback) = play(fixture, in: take)
        var moments: [Moment] = []
        let viewModel = take.viewModel
        while !playback.isFinished || uptime < start + fixture.duration + 0.3 {
            moments.append(Moment(
                time: uptime, heard: viewModel.speechTracker.position, offset: viewModel.engine.offset,
                playing: viewModel.isPlaying, hint: viewModel.showsPausedHint
            ))
            try await Task.sleep(for: .milliseconds(10))
        }
        return moments
    }

    private func play(_ fixture: SpeechFixture, in take: Take) -> (start: TimeInterval, playback: AudioPlayback) {
        let camera = take.camera.tap
        let meter = take.meter.tap
        let playback = AudioPlayback(fixture) { buffer in
            camera.receive(buffer)
            meter.receive(buffer)
        }
        return (playback.start(), playback)
    }

    /// A finger moving the text in small steps, the way a drag reports, until `word` is on the guide.
    private func drag(_ take: Take, toWord word: Int) async throws {
        let viewModel = take.viewModel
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

    // MARK: - Setup

    /// Word `word` of the prompter's count in the recording's count (they differ only where the two tokenizers do).
    private func audio(_ word: Int, _ take: Take, _ count: Int) -> Int {
        let recorded = take.fixture.wordEnds.count
        guard count != recorded, count > 0 else { return min(word, recorded) }
        return min(recorded, Int((Double(word) * Double(recorded) / Double(count)).rounded()))
    }

    private static var timedWords: [String: [TimedWord]] = [:]

    private func makeFixture(_ sample: SpeechSample) async throws -> SpeechFixture {
        let words: [TimedWord]
        if let heard = Self.timedWords[sample.name] {
            words = heard
        } else {
            words = try await CaptionTranscriber.transcript(in: sample.url, language: .language(sample.language), script: sample.script).words
            Self.timedWords[sample.name] = words
        }
        return try SpeechFixture.load(sample, lead: 0.5, timedWords: words)
    }

    /// The prompter as the app builds it, Voice Following on, countdown off, the look's text size.
    private func makeTake(_ sample: SpeechSample, fixture: SpeechFixture, look: Look) -> Take {
        let defaults = TestDefaults()
        let script = TestData.script(text: sample.script)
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
        let camera = PlaybackCamera()
        let meter = PlaybackAudioMeter()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script.id, mode: .selfie),
            library: library, takes: TakeLibraryService(repository: FakeTakeRepository()), preferences: preferences,
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(),
            camera: camera, audio: meter, microphones: FakeMicrophones(), speech: SpeechRecognitionManager(),
            languages: TestData.languages(defaults: defaults.defaults),
            remote: RemoteControlService(transport: FakeRemoteTransport()), toast: ToastService()
        )
        return Take(viewModel: viewModel, camera: camera, meter: meter, defaults: defaults, fixture: fixture, look: look)
    }

    /// The text as this screen would lay it out: the look's size in the mode's window (68% of an iPhone, 52% of an iPad less its
    /// margins; Studio the whole width), about half a size per character, a CJK character two.
    private func layOut(_ take: Take) {
        let viewModel = take.viewModel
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

    private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) async throws -> Bool {
        let deadline = uptime + timeout
        while !condition() {
            guard uptime < deadline else { return false }
            try await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    private func notValidated(_ language: CueLanguage, _ reason: String) throws -> Never {
        print("RELOCK \(language.rawValue) \(Self.device) \(Look.current.rawValue): NOT VALIDATED · \(reason)")
        try Test.cancel("\(language.rawValue) not validated: \(reason)")
    }

    private static func recognizer(for language: CueLanguage) async -> String {
        switch await SpeechLocaleResolver().resolve(.language(language)) {
        case .success(let route): "\(route.engine) \(route.locale.identifier(.bcp47))"
        case .failure: "no recognizer"
        }
    }

    /// The model, as `iPhone16,1`.
    private static var device: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) } ?? "device"
    }
}
