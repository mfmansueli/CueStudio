//
//  PrompterConvergenceTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Observation
import Testing
@testable import Cue_Studio

/// Every place where the prompter's screen measures itself and writes the measure into state must settle: the same measure again changes
/// nothing (no redraw, which would measure again), and two layouts answering each other stop after a few rounds. The screen froze on 17/12/2026
/// when one didn't (the text's paragraph frames put the text back at its word, which redrew the text, which reported its frames again). Also
/// the display link, which runs only while the text plays and never after the recorder closed.
@MainActor
@Suite("Prompter convergence")
struct PrompterConvergenceTests {
    /// Counts what Observation tells the screen.
    private final class Told: @unchecked Sendable {
        var count = 0
    }

    @Observable
    final class Box {
        var value = 0
        var engine = PrompterScrollEngine()
    }

    /// Whether `act` tells a view that read `read` to redraw.
    private func tells(_ read: @escaping () -> Void, when act: () -> Void) -> Bool {
        let told = Told()
        withObservationTracking { read() } onChange: { told.count += 1 }
        act()
        return told.count > 0
    }

    /// How many of `rounds` tell a view that read `read` to redraw.
    private func redraws(of read: @escaping () -> Void, rounds: Int, act: (Int) -> Void) -> Int {
        (0..<rounds).filter { round in tells(read, when: { act(round) }) }.count
    }

    // MARK: - The rule

    /// What the audit leans on: an equal value assigned tells nobody, a mutating call always does. So every measure written through a
    /// mutating call (the scroll engine, an array's element) must be compared first.
    @Test func anEqualValueTellsNobodyButAMutatingCallAlwaysDoes() {
        let box = Box()
        #expect(!tells({ _ = box.value }, when: { box.value = 0 }))
        #expect(tells({ _ = box.value }, when: { box.value = 1 }))
        #expect(tells({ _ = box.engine }, when: { box.engine.seek(to: 0) }), "seek(to:) where it already is still tells")
    }

    // MARK: - Selfie's measures

    @Test func theSameScreenMeasuresNeverRedrawTheScreen() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        let measures: [(PrompterViewModel) -> Void] = [
            { $0.screenMeasured(CGSize(width: 402, height: 874)) },
            { $0.measured { $0.topInset = 62 } },
            { $0.measured { $0.topBarBottom = 106 } },
            { $0.measured { $0.topBarCenter = 84 } },
            { $0.measured { $0.toolbarTop = 640 } },
            { $0.measured { $0.cardTop = 600 } },
            { $0.measured { $0.lensSide = nil } },
            { $0.cameraImageMoved(to: CGRect(x: 0, y: 0, width: 402, height: 874)) },
        ]
        for measure in measures { measure(viewModel) }
        let redrawn = redraws(of: { _ = viewModel.screenMetrics }, rounds: 50, act: { round in measures[round % measures.count](viewModel) })
        #expect(redrawn == 0)
        // A screen with no size yet is never written.
        #expect(!tells({ _ = viewModel.screenMetrics }, when: { viewModel.screenMeasured(.zero) }))
        await viewModel.disappear()
    }

    @Test func theSameStudioFrameNeverRedraws() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: recorder.library.scripts.first?.id, mode: .studio))
        let frame = CGRect(x: 0, y: 120, width: 402, height: 600)
        viewModel.studioTextFrame = frame
        #expect(redraws(of: { _ = viewModel.studioTextFrame }, rounds: 20, act: { _ in viewModel.studioTextFrame = frame }) == 0)
        await viewModel.disappear()
    }

    // MARK: - The text's layout

    /// The text at the top, and placed where the last take stopped: the same layout reported again moves nothing and redraws nothing.
    @Test(arguments: [false, true])
    func theSameLayoutAgainChangesNothing(placed: Bool) async {
        let script = ContinuationData.script()
        let takes = placed ? [ContinuationData.take(1, of: script, until: "Segunda parte")] : []
        let recorder = ContinuationRecorder(script: script, takes: takes, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect((viewModel.placedText != nil) == placed)
        let offset = viewModel.engine.offset
        let redrawn = redraws(of: { _ = viewModel.engine; _ = viewModel.paragraphFrames }, rounds: 10, act: { _ in recorder.layOut(viewModel) })
        #expect(redrawn == 0, "the same layout redrew the text \(redrawn) times")
        #expect(viewModel.engine.offset == offset)
        await viewModel.disappear()
    }

    /// Two layouts that answer each other (the box narrowing and widening, a line that wraps one way and then the other) stop moving the
    /// text after a few rounds, wherever it was put.
    @Test func twoLayoutsAnsweringEachOtherSettle() async {
        let script = ContinuationData.script()
        let recorder = ContinuationRecorder(
            script: script, takes: [ContinuationData.take(1, of: script, until: "Segunda parte")], scrollMode: .steady
        )
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText != nil)
        // Each new layout tells the engine its new height (that redraw is the layout's own); what must stop is the text being put back
        // at its word: past `LayoutAnchor.seekBudget` the word is let go and the text stays where it is.
        var moves = 0
        for round in 0..<400 {
            let before = viewModel.engine.offset
            recorder.layOut(viewModel, wordsPerLine: round.isMultiple(of: 2) ? 5 : 6)
            if abs(viewModel.engine.offset - before) > LayoutAnchor.tolerance { moves += 1 }
        }
        #expect(moves <= LayoutAnchor.seekBudget + 2, "the layouts moved the text \(moves) times in 400 rounds")
        #expect(viewModel.layoutAnchor == nil, "the word should have been let go")
        await viewModel.disappear()
    }

    /// Reporting the layout never puts the text at a word of its own: the word only comes from the creator or a take (`putText`,
    /// `putBackPlace`, `keepPlaceWhileTheBoxNarrows`, `followFromTheText`), so a loop can't keep renewing it.
    @Test func aLayoutReportNeverPlacesTheTextAnew() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.layoutAnchor == nil && viewModel.placedText == nil)
        for round in 0..<50 { recorder.layOut(viewModel, wordsPerLine: 4 + round % 3) }
        #expect(viewModel.layoutAnchor == nil && viewModel.engine.offset == 0)
        await viewModel.disappear()
    }

    // MARK: - The display link

    @Test func theDisplayLinkRunsOnlyWhileTheTextPlays() async {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: recorder.library.scripts.first?.id, mode: .studio))
        recorder.layOut(viewModel)
        #expect(!viewModel.drivesText)
        viewModel.play()
        viewModel.play()
        #expect(viewModel.isPlaying && viewModel.drivesText)
        viewModel.pause()
        #expect(!viewModel.drivesText)
        viewModel.play()
        await viewModel.disappear()
        #expect(!viewModel.isPlaying && !viewModel.drivesText, "the recorder closed with its display link running")
        // A command that arrives late (a key, the watch, a remote) after the recorder closed starts nothing.
        viewModel.play()
        #expect(!viewModel.isPlaying && !viewModel.drivesText)
    }

    @Test func leavingDuringTheCountdownRecordsNothing() async throws {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        recorder.preferences.camera.countdown = .three
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        #expect(viewModel.countdown != nil)
        await viewModel.disappear()
        // Proving something doesn't happen: past the countdown's three seconds.
        try await Task.sleep(for: .seconds(3.5))
        #expect(!viewModel.isRecording && viewModel.countdown == nil && !viewModel.drivesText)
        #expect(recorder.camera.recordingsStarted == 0)
    }

    // MARK: - Every frame

    /// The text view asks for the paragraphs every frame while the text plays: they are worked out again only when the script's text changes.
    @Test func theParagraphsFollowTheScriptsText() async throws {
        let recorder = ContinuationRecorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        let script = try #require(viewModel.script)
        #expect(viewModel.paragraphs == CueParser.paragraphs(in: script.text))
        #expect(viewModel.paragraphs == viewModel.paragraphs)
        recorder.library.update(script.id) { $0.text = "One.\nTwo." }
        #expect(viewModel.paragraphs == ["One.", "Two."])
        await viewModel.disappear()
    }
}
