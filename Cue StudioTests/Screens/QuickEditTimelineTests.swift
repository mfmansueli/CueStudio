//
//  QuickEditTimelineTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("Quick edit timeline")
struct QuickEditTimelineTests {
    private struct Scenario {
        let viewModel: QuickEditViewModel
        let player: FakeEditPlayback
    }

    private func makeScenario(duration: TimeInterval = 21.6) async -> Scenario {
        var take = TestData.take(scriptID: nil, number: 1)
        take.duration = duration
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = duration
        let player = FakeEditPlayback()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: player, styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        return Scenario(viewModel: viewModel, player: player)
    }

    /// Three clips: 0–7.1, 7.1–10.1 ("não, pera"), 10.1–21.6.
    private func split(_ scenario: Scenario) {
        scenario.player.seek(to: 7.1)
        scenario.viewModel.clips.selectClipAtPlayhead()
        scenario.viewModel.clips.splitClip()
        scenario.player.seek(to: 10.1)
        scenario.viewModel.clips.splitClip()
        scenario.viewModel.selection = nil
    }

    // MARK: - What it shows

    @Test func theInputFollowsTheEdit() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        split(scenario)
        let segments = viewModel.edit.timeline.segments
        var timeline = viewModel.edit.timeline
        var middle = segments[1]
        middle.speed = 1.5
        middle.zoom = .pushIn
        middle.isMuted = true
        timeline.replaceSegment(middle)
        viewModel.changeEdit { $0.timeline = timeline }
        let input = viewModel.timelineInput(heightClass: .regular)
        #expect(input.clips.map(\.start) == [0, 7.1, 9.1])
        let speed = 1.5.formatted(.number.precision(.fractionLength(0...2)).locale(.interface)) + "×"
        #expect(input.clips[1].badge == "\(speed) · Push in · Muted")
        #expect(input.clips[0].badge == nil)
        #expect(abs(input.duration - 20.6) < 0.000_1)
        #expect(input.pointsPerSecond == 44)
    }

    @Test func aPanelMakesTheTimelineCompactAndFocused() async {
        let viewModel = await makeScenario().viewModel
        viewModel.panel = .captions
        let input = viewModel.timelineInput(heightClass: .regular)
        #expect(input.panelIsOpen)
        #expect(input.focusedLane == .captions)
    }

    @Test func pausesShowOnlyWhilePausesIsOpen() async {
        let viewModel = await makeScenario().viewModel
        viewModel.changeEdit { $0.suggestions = [CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 4.1, end: 5), confidence: 1)] }
        #expect(viewModel.timelineInput(heightClass: .regular).pauses.isEmpty)
        viewModel.panel = .pauses
        let pauses = viewModel.timelineInput(heightClass: .regular).pauses
        #expect(pauses.count == 1)
        #expect(pauses[0].isMarked)
    }

    // MARK: - Taps

    @Test func tapsPickOrLetGo() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let clip = viewModel.edit.timeline.segments[0].id
        viewModel.tapTimeline(.clip(clip))
        #expect(viewModel.selection == .clip(clip))
        viewModel.tapTimeline(nil)
        #expect(viewModel.selection == nil)
        viewModel.tapTimeline(.cover)
        #expect(viewModel.cover.coverStudio != nil)
        viewModel.cover.coverStudio = nil
        viewModel.tapTimeline(.lane(.text))
        #expect(viewModel.toolMenu == .text)
        #expect(viewModel.panel == nil)
        viewModel.tapTimeline(nil)
        #expect(viewModel.toolMenu == nil)
    }

    /// The timeline's "+" (owner, 16/12/2026): each way opens its own place, in the sequence, and waits while there is nothing to add to.
    @Test func thePlusOpensTheRecorderFilesPhotosOrTheOtherTakes() async {
        let viewModel = await makeScenario().viewModel
        #expect(viewModel.addSources == [.camera, .photos, .files])
        viewModel.addClip(from: .photos)
        #expect(viewModel.sheet == .media)
        #expect(viewModel.overlays.mediaInsertMode == .sequence)
        #expect(viewModel.overlays.mediaSheetOpening == .photos)
        viewModel.sheet = nil
        viewModel.addClip(from: .files)
        #expect(viewModel.clips.picksVideoFile)
        viewModel.clips.picksVideoFile = false
        viewModel.addClip(from: .camera)
        // The script and the network of the video being edited, in Selfie, and a take that comes back here.
        #expect(viewModel.clips.recorder?.scriptID == viewModel.take.scriptID)
        #expect(viewModel.clips.recorder?.platform == viewModel.take.platform)
        #expect(viewModel.clips.recorder?.editedTakeID == viewModel.take.id)
        #expect(viewModel.clips.recorder?.mode == .selfie)
        viewModel.clips.recorder = nil
        viewModel.panel = .pauses
        #expect(viewModel.addSources.isEmpty)
    }

    @Test func aTrackOpensItsToolsAndASecondTapPutsTheMainOnesBack() async {
        let viewModel = await makeScenario().viewModel
        // The captions track opens the panel the main bar's Captions opens; a second tap closes it (owner, 07/11/2026).
        viewModel.tapTimeline(.lane(.captions))
        #expect(viewModel.toolMenu == nil)
        #expect(viewModel.panel == .captions || viewModel.panel == .autoCaptions)
        viewModel.tapTimeline(.lane(.captions))
        #expect(viewModel.panel == nil)
        // Music, voice-over and the audio shortcut all open Audio, which lights all three.
        viewModel.tapTimeline(.lane(.voiceOver))
        #expect(viewModel.toolMenu == .audio)
        #expect(viewModel.timelineInput(heightClass: .regular).activeLanes == [.music, .voiceOver, .audio])
        // Another track swaps the tools; a clip lets go of them.
        viewModel.tapTimeline(.lane(.text))
        #expect(viewModel.toolMenu == .text)
        viewModel.tapTimeline(.clip(viewModel.edit.timeline.segments[0].id))
        #expect(viewModel.toolMenu == nil)
    }

    @Test func aClipPanelStaysWhenAnotherClipIsPicked() async {
        let scenario = await makeScenario()
        split(scenario)
        let viewModel = scenario.viewModel
        let segments = viewModel.edit.timeline.segments
        viewModel.tapTimeline(.clip(segments[0].id))
        viewModel.panel = .speed
        viewModel.tapTimeline(.clip(segments[2].id))
        #expect(viewModel.panel == .speed)
        #expect(viewModel.selection == .clip(segments[2].id))
        viewModel.tapTimeline(nil)
        #expect(viewModel.panel == nil)
    }

    @Test func whilePausesIsOpenOnlyPausesAnswer() async {
        let viewModel = await makeScenario().viewModel
        let pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 4.1, end: 5), confidence: 1)
        viewModel.changeEdit { $0.suggestions = [pause] }
        viewModel.panel = .pauses
        viewModel.tapTimeline(.clip(viewModel.edit.timeline.segments[0].id))
        #expect(viewModel.selection == nil)
        // Canvas 2 F10: the first tap lights its card, the second takes the mark off.
        viewModel.tapTimeline(.pause(pause.id))
        #expect(viewModel.clips.highlightedCleanUpID == pause.id)
        #expect(viewModel.timelineInput(heightClass: .regular).pauses.first?.isMarked == true)
        viewModel.tapTimeline(.pause(pause.id))
        #expect(viewModel.timelineInput(heightClass: .regular).pauses.first?.isMarked == false)
    }

    // MARK: - Zoom

    @Test func zoomStaysWithinItsRange() async {
        let viewModel = await makeScenario().viewModel
        viewModel.setTimelineZoom(9)
        #expect(viewModel.timelineZoom == 5)
        viewModel.setTimelineZoom(0.1)
        #expect(viewModel.timelineZoom == 0.35)
        #expect(viewModel.timelineInput(heightClass: .regular).pointsPerSecond == 44 * 0.35)
    }

    // MARK: - Handles

    /// Task 1, by the handles: split before the mistake, then pull the next clip's start past it.
    @Test func aClipsLeftHandleCutsAMistakeAndCompensates() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.seek(to: 7.1)
        viewModel.clips.selectClipAtPlayhead()
        viewModel.clips.splitClip()
        let right = viewModel.edit.timeline.segments[1].id
        scenario.player.seek(to: 2)
        viewModel.beginTimelineHandle(.clip(right, .start), snapTimes: [])
        let result = viewModel.moveTimelineHandle(by: 3)
        #expect(abs(viewModel.edit.timeline.segments[1].sourceStart - 10.1) < 0.000_1)
        #expect(result.label == DurationText.tenths(11.5))
        #expect(abs(result.compensation + 3) < 0.000_1)
        // The preview showed the clip's new first frame while the handle was held.
        #expect(abs(scenario.player.currentTime - 7.1) < 0.000_1)
        viewModel.endTimelineHandle()
        #expect(scenario.player.currentTime == 2)
        #expect(abs(viewModel.edit.editedDuration - 18.6) < 0.000_1)
        // The whole drag is one undo step.
        viewModel.undo()
        #expect(viewModel.edit.timeline.segments[1].sourceStart == 7.1)
    }

    /// The preview hears when a finger holds a handle and when it lifts (`EditPlayback.holdsHandle`).
    @Test func thePreviewKnowsWhileAHandleIsHeld() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let first = viewModel.edit.timeline.segments[0].id
        viewModel.beginTimelineHandle(.clip(first, .start), snapTimes: [])
        _ = viewModel.moveTimelineHandle(by: 1)
        #expect(scenario.player.holdsHandle)
        viewModel.endTimelineHandle()
        #expect(!scenario.player.holdsHandle)
    }

    @Test func movingAHandleBackBringsTheClipBack() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let clip = viewModel.edit.timeline.segments[0].id
        viewModel.beginTimelineHandle(.clip(clip, .end), snapTimes: [])
        viewModel.moveTimelineHandle(by: -5)
        #expect(abs(viewModel.edit.editedDuration - 16.6) < 0.000_1)
        viewModel.moveTimelineHandle(by: 0)
        #expect(abs(viewModel.edit.editedDuration - 21.6) < 0.000_1)
        viewModel.endTimelineHandle()
        #expect(!viewModel.canUndo)
    }

    @Test func aHandleSticksToASnapTime() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let clip = viewModel.edit.timeline.segments[0].id
        viewModel.beginTimelineHandle(.clip(clip, .end), snapTimes: [15])
        viewModel.moveTimelineHandle(by: -6.55)
        #expect(abs(viewModel.edit.editedDuration - 15) < 0.000_1)
        viewModel.endTimelineHandle()
    }

    @Test func aTextsHandleChangesWhenItEnds() async throws {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.seek(to: 1)
        viewModel.overlays.addStyledText(.title)
        let id = try #require(viewModel.selectedTextID)
        let span = try #require(viewModel.overlays.editedSpan(ofText: id))
        viewModel.beginTimelineHandle(.item(.text, id, .end), snapTimes: [])
        let result = viewModel.moveTimelineHandle(by: 1)
        viewModel.endTimelineHandle()
        let now = try #require(viewModel.overlays.editedSpan(ofText: id))
        #expect(abs(now.end - (span.end + 1)) < 0.001)
        #expect(result.label.hasSuffix("s"))
    }

    /// Holding a picked text's body moves it in time, its length kept; it sticks to a cut by its start or its end, and the drag
    /// is one undo step.
    @Test func draggingATextsBodyMovesItKeepingItsLengthAndSnaps() async throws {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.seek(to: 1)
        viewModel.overlays.addStyledText(.title)
        let id = try #require(viewModel.selectedTextID)
        let span = try #require(viewModel.overlays.editedSpan(ofText: id))
        let steps = viewModel.document.history.past.count
        // Within the snapping distance of a cut (6 pt at 44 pt a second: about 0.14 s).
        let reach = TimeInterval(TimelineSnapping.distance / TimelineGeometry.basePointsPerSecond)
        viewModel.beginTimelineHandle(.move(.text, id), snapTimes: [span.start, span.end, 10, 15])
        viewModel.moveTimelineHandle(by: 3)
        var now = try #require(viewModel.overlays.editedSpan(ofText: id))
        #expect(abs(now.start - (span.start + 3)) < 0.001)
        #expect(abs(now.duration - span.duration) < 0.001)
        // Its start comes near 10 s: it sticks there.
        let result = viewModel.moveTimelineHandle(by: 10 - span.start - reach / 2)
        now = try #require(viewModel.overlays.editedSpan(ofText: id))
        #expect(abs(now.start - 10) < 0.001)
        #expect(result.label == DurationText.editor(10))
        // Its end comes near 15 s: it ends there.
        viewModel.moveTimelineHandle(by: 15 - span.end + reach / 2)
        now = try #require(viewModel.overlays.editedSpan(ofText: id))
        #expect(abs(now.end - 15) < 0.001)
        #expect(abs(now.duration - span.duration) < 0.001)
        viewModel.endTimelineHandle()
        #expect(viewModel.document.history.past.count == steps + 1)
        viewModel.undo()
        let back = try #require(viewModel.overlays.editedSpan(ofText: id))
        #expect(abs(back.start - span.start) < 0.001)
    }

    @Test func aBodyDragPastTheEndStopsAtTheEnd() async throws {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        scenario.player.seek(to: 1)
        viewModel.overlays.addStyledText(.title)
        let id = try #require(viewModel.selectedTextID)
        let span = try #require(viewModel.overlays.editedSpan(ofText: id))
        viewModel.beginTimelineHandle(.move(.text, id), snapTimes: [])
        viewModel.moveTimelineHandle(by: 100)
        viewModel.endTimelineHandle()
        let now = try #require(viewModel.overlays.editedSpan(ofText: id))
        #expect(abs(now.end - viewModel.edit.editedDuration) < 0.001)
        #expect(abs(now.duration - span.duration) < 0.001)
    }

    /// Task 3: the end of a line moves +0.2 s, never into the next line.
    @Test func aCaptionsEndStopsAtTheNextLine() async {
        let scenario = await makeScenario()
        let viewModel = scenario.viewModel
        let line = CaptionCue(text: "e caudo de cana do lado.", start: 14.6, end: 16.2, origin: .manual)
        let next = CaptionCue(text: "Segue pra ver os outros quatro.", start: 17.8, end: 20.6, origin: .manual)
        viewModel.changeEdit {
            $0.captions = [line, next]
            $0.showsCaptions = true
        }
        viewModel.selection = .caption(line.id)
        viewModel.beginTimelineHandle(.item(.caption, line.id, .end), snapTimes: [])
        viewModel.moveTimelineHandle(by: 0.2)
        #expect(abs((viewModel.edit.captions.first { $0.id == line.id }?.end ?? 0) - 16.4) < 0.001)
        viewModel.moveTimelineHandle(by: 5)
        #expect(abs((viewModel.edit.captions.first { $0.id == line.id }?.end ?? 0) - 17.8) < 0.001)
        viewModel.endTimelineHandle()
    }
}
