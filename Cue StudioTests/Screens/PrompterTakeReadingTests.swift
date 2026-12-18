//
//  PrompterTakeReadingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What each take notes of the script it read (`TakeReading`), however it ends, and that it is saved with its take or not at all.
@MainActor
@Suite("Prompter take reading")
struct PrompterTakeReadingTests {
    private func reading(_ recorder: ContinuationRecorder) throws -> TakeReading {
        try #require(recorder.takes.takes.first?.reading)
    }

    @Test func voiceFollowingNotesTheLastWordHeardNotTheScroll() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        let reading = try reading(recorder)
        #expect(reading.start == .top && reading.followedVoice)
        let part = try #require(recorder.repository.takes.first?.part)
        #expect(part.number == nil, "its words say which part it is")
        #expect(recorder.words(at: reading.end) == "segunda parte o")
        #expect(recorder.repository.takes.first?.reading == reading, "in the same write as the take")
        await viewModel.disappear()
    }

    /// The recognizer is a moment behind the voice: what was said right before Stop arrives while the camera closes the file.
    @Test func wordsThatArriveWhileTheFileClosesStillCount() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "ela ainda não está pronta")
        recorder.camera.whileStopping = { await recorder.read(viewModel, from: "ela ainda não está pronta", until: "Então eu corto") }
        await viewModel.stopRecording()
        #expect(recorder.words(at: try reading(recorder).end) == "entao eu corto")
        await viewModel.disappear()
    }

    /// What is said while the text is paused isn't read from it, at Stop as before.
    @Test func wordsSaidWhilePausedDontCount() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Eu anoto a minha")
        viewModel.pause()
        recorder.camera.whileStopping = {
            recorder.speech.say("eu anoto a minha em um caderno azul")
            for _ in 0..<200 { await Task.yield() }
        }
        await viewModel.stopRecording()
        #expect(recorder.words(at: try reading(recorder).end) == "eu anoto a")
        await viewModel.disappear()
    }

    /// The text stops once its last line is on the guide; the creator still reads that line.
    @Test func theLastLineIsReadAfterTheTextStops() async throws {
        let recorder = ContinuationRecorder(script: ContinuationData.script("Um dois três quatro cinco.\n\nSeis sete oito nove dez.", language: nil))
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Seis sete")
        recorder.run(viewModel, for: 3)
        #expect(!viewModel.isPlaying, "the last line is on the guide")
        await recorder.read(viewModel, from: "Seis sete", until: nil)
        await viewModel.stopRecording()
        #expect(try reading(recorder).end == ScriptPlace(paragraph: 2, character: 0))
        await viewModel.disappear()
    }

    @Test func leavingMidTakeNotesWhereItGot() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.disappear()
        let reading = try reading(recorder)
        #expect(reading.followedVoice, "asked before recognition stopped")
        #expect(recorder.words(at: reading.end) == "segunda parte o")
    }

    @Test func aTakeACallEndsNotesWhereItGot() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        let clip = RecordedClip(url: URL.temporaryDirectory.appending(path: "take-\(UUID().uuidString).mov"), duration: 20)
        recorder.camera.onRecordingEnded?(clip, .interrupted)
        #expect(recorder.words(at: try reading(recorder).end) == "segunda parte o")
        await viewModel.disappear()
    }

    /// Steady says where the text was, not what was said.
    @Test func steadyNotesTheWordOnTheLine() async throws {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        recorder.scroll(viewModel, until: "caderno azul")
        await viewModel.stopRecording()
        let reading = try reading(recorder)
        #expect(!reading.followedVoice)
        #expect(reading.end == ContinuationData.place("caderno azul", in: ContinuationData.script()))
        // To the end: the last line waits on the guide, and nothing scrolls past it.
        await viewModel.retake()
        await viewModel.recordButtonTapped()
        recorder.scroll(viewModel, until: nil)
        await viewModel.stopRecording()
        #expect(try self.reading(recorder).end == ScriptPlace(paragraph: 4, character: 0))
        await viewModel.disappear()
    }

    @Test func aTextThatNeverMovedStopsWhereItStarted() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await viewModel.stopRecording()
        let reading = try reading(recorder)
        #expect(reading.start == .top && reading.end == .top)
        await viewModel.disappear()
    }

    /// Without a script nothing says what goes with what: each take is a video of its own, as it always was.
    @Test func aFreestyleTakeReadsNothing() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: nil, mode: .selfie))
        await viewModel.recordButtonTapped()
        await viewModel.stopRecording()
        await viewModel.recordNextTake()
        await viewModel.recordButtonTapped()
        await viewModel.stopRecording()
        let takes = recorder.takes.takes
        #expect(takes.count == 2 && takes.allSatisfy { $0.reading == nil && $0.part?.number == 1 })
        #expect(Set(takes.compactMap(\.part?.video)).count == 2)
        let last = try #require(takes.first)
        #expect(recorder.takes.parts(of: last, script: nil).parts.map(\.take) == [last])
        await viewModel.disappear()
    }

    // MARK: - Takes that couldn't be saved, or were cut short

    /// Lost mid-way, a take says how far it got (every few seconds, and when Cue leaves the screen), so it comes back as the part it was.
    @Test func aTakeLostMidwaySaysHowFarItGot() async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let folder = URL.temporaryDirectory.appending(path: "continuation-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "take-lost.mov")
        try Data("frames".utf8).write(to: file)
        recorder.camera.clipURL = file
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        viewModel.recordingSeconds = PrompterViewModel.recoveryNoteSeconds
        #expect(recorder.words(at: TakeRecoveryNote.read(for: file)?.reading?.end) == "segunda parte o")
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        viewModel.sceneChanged(isActive: false)
        #expect(recorder.words(at: TakeRecoveryNote.read(for: file)?.reading?.end) == "terceira parte a")
        await viewModel.stopRecording()
        await viewModel.disappear()
    }

    /// A full iPhone: no take and no place now; both come back together at a launch with room.
    @Test(arguments: [false, true])
    func aTakeThatCouldntBeSavedComesBackWithItsPlace(_ editedSince: Bool) async throws {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let folder = URL.temporaryDirectory.appending(path: "continuation-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "take-full.mov")
        try Data("frames".utf8).write(to: file)
        recorder.camera.clipURL = file
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        // Lost mid-way (a crash), it says where it started and nothing more.
        let lost = try #require(TakeRecoveryNote.read(for: file)?.reading)
        #expect(lost.start == .top && lost.end == .top)
        let part = try #require(TakeRecoveryNote.read(for: file)?.part)
        await recorder.read(viewModel, until: "Segunda parte")
        recorder.repository.failsToSave = true
        await viewModel.stopRecording()
        #expect(recorder.takes.takes.isEmpty)
        await viewModel.disappear()

        recorder.repository.failsToSave = false
        var script = try #require(recorder.library.scripts.first)
        if editedSince { script.version += 1 }
        await TakeRecovery.recover(
            into: recorder.takes, camera: CameraSettings(), launchedAt: Date().addingTimeInterval(60), folder: folder,
            inspect: { _ in .recover(duration: 20) }, script: { _ in script }
        )
        let take = try #require(recorder.takes.takes.first)
        #expect(take.part == part, "still of its video")
        if editedSince {
            #expect(take.reading == nil, "its places are in a text that isn't there any more")
        } else {
            #expect(recorder.words(at: take.reading?.end) == "segunda parte o")
        }
    }
}
