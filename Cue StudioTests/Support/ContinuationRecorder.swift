//
//  ContinuationRecorder.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A recorder over one library of scripts and takes that a test can close and open again, for where each take starts
/// (`PrompterViewModel+Continuation`). Voices are scripted and the text is laid out by `layOut`.
@MainActor
final class ContinuationRecorder {
    /// The prompter's clock, moved by the test.
    final class Clock {
        var now: TimeInterval = 100
    }

    let defaults = TestDefaults()
    let library: ScriptLibraryService
    let repository: FakeTakeRepository
    let takes: TakeLibraryService
    let preferences: PreferencesService
    let languages: LanguageService
    let camera = FakeCamera()
    let toast = ToastService()
    let clock = Clock()
    private(set) var speech = FakeSpeechTranscriber()

    init(script: Script = ContinuationData.script(), takes: [Take] = [], scrollMode: ScrollMode = .voice) {
        library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        repository = FakeTakeRepository(takes: takes)
        self.takes = TakeLibraryService(repository: repository)
        self.takes.load()
        preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        preferences.prompter.scrollMode = scrollMode
        languages = TestData.languages(defaults: defaults.defaults)
    }

    func tearDown() {
        defaults.tearDown()
    }

    /// Opens the recorder, as a tap on Record does: on screen and listening, the text not laid out yet (`layOut`).
    func open(_ launch: PrompterLaunch? = nil) async -> PrompterViewModel {
        speech = FakeSpeechTranscriber()
        camera.status = .running
        let viewModel = PrompterViewModel(
            launch: launch ?? PrompterLaunch(scriptID: library.scripts.first?.id, mode: .selfie),
            library: library, takes: takes, preferences: preferences, profile: CreatorProfileService(defaults: defaults.defaults),
            rules: TestData.rulesService(), camera: camera, audio: FakeAudioMeter(), microphones: FakeMicrophones(), speech: speech,
            languages: languages, remote: RemoteControlService(transport: FakeRemoteTransport()), toast: toast,
            microphone: MicrophoneAccess(isDenied: { false }), clock: { [clock] in clock.now }
        )
        await viewModel.appear()
        if preferences.prompter.scrollMode == .voice, viewModel.reviewingTake == nil, viewModel.hasScript { await Wait.until { viewModel.followsSpeech } }
        return viewModel
    }

    /// The text laid out with this many words to a line, reported paragraph by paragraph as the screen does.
    func layOut(_ viewModel: PrompterViewModel, wordsPerLine: Int = 5) {
        var top = 0.0
        var frames: [Range<Double>] = []
        for paragraph in viewModel.paragraphs {
            let lines = (Double(ReadTime.wordCount(in: paragraph)) / Double(wordsPerLine)).rounded(.up)
            frames.append(top..<(top + max(1, lines) * viewModel.lineHeight))
            top += max(1, lines) * viewModel.lineHeight + 20
        }
        viewModel.updateLayout(contentHeight: top - 20)
        for (index, frame) in frames.enumerated() { viewModel.updateParagraphFrame(frame, at: index) }
        viewModel.updateLayout(contentHeight: top - 20)
    }

    /// The creator reads the script's words from `start` up to `stop` (nil: to its end), heard a few words at a time.
    func read(_ viewModel: PrompterViewModel, from start: String? = nil, until stop: String?) async {
        guard let script = viewModel.script else { return }
        let words = ScriptWords(text: script.text, language: viewModel.listeningLanguage)
        let first = start.map { words.word(at: ContinuationData.place($0, in: script)) } ?? 0
        let last = words.word(at: ContinuationData.place(stop, in: script))
        for end in stride(from: first + 3, to: last, by: 3).map({ $0 }) + [last] {
            let heard = words.tokens[max(first, end - 8)..<end].joined(separator: " ")
            let before = viewModel.voiceMetrics.alignment.count
            speech.say(heard)
            await Wait.until { viewModel.voiceMetrics.alignment.count > before || viewModel.speechTracker.position >= end }
        }
        run(viewModel, for: 0.5)
    }

    /// Display frames, with the prompter's clock.
    func run(_ viewModel: PrompterViewModel, for seconds: TimeInterval) {
        for _ in 0..<Int(seconds * 60) {
            clock.now += 1.0 / 60
            viewModel.advance(by: 1.0 / 60)
        }
    }

    /// The text scrolls (Steady) until `phrase` is on the line; nil: to its end.
    func scroll(_ viewModel: PrompterViewModel, until phrase: String?) {
        guard let script = viewModel.script, let words = viewModel.currentWords() else { return }
        let wanted = words.word(at: ContinuationData.place(phrase, in: script))
        for _ in 0..<100_000 where !viewModel.engine.isAtEnd && (viewModel.wordOnTheGuide() ?? 0) < wanted {
            clock.now += 1.0 / 60
            viewModel.advance(by: 1.0 / 60)
        }
    }

    /// The words the script goes on with where the take says it stopped or started.
    func words(at place: ScriptPlace?) -> String {
        guard let script = library.scripts.first else { return "" }
        return ContinuationData.words(at: place, in: script)
    }
}
