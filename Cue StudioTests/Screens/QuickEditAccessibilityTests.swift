//
//  QuickEditAccessibilityTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What VoiceOver does in the editor where a finger drags: the playhead jumps from cut to cut, a text or a photo moves a step at
/// a time and grows or shrinks, every bar of the timeline is reached, picked and moved or trimmed (music and voice-overs too), each
/// an undo step, and escape steps back one layer at a time.
@MainActor
@Suite("Quick edit with VoiceOver")
struct QuickEditAccessibilityTests {
    private func makeViewModel() async -> (QuickEditViewModel, FakeEditPlayback) {
        var take = TestData.take(scriptID: nil, number: 1)
        take.duration = 20
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 20
        let player = FakeEditPlayback()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor, drafts: FakeDraftStore(), toast: ToastService(),
            player: player, mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        return (viewModel, player)
    }

    @Test func thePlayheadJumpsFromCutToCut() async {
        let (viewModel, player) = await makeViewModel()
        player.seek(to: 6)
        viewModel.clips.selectClipAtPlayhead()
        viewModel.clips.splitClip()
        player.seek(to: 12)
        viewModel.clips.selectClipAtPlayhead()
        viewModel.clips.splitClip()
        player.seek(to: 2)
        viewModel.jumpToCut(forward: true)
        #expect(abs(player.currentTime - 6) < 0.05)
        viewModel.jumpToCut(forward: true)
        #expect(abs(player.currentTime - 12) < 0.05)
        viewModel.jumpToCut(forward: true)
        #expect(abs(player.currentTime - 20) < 0.05)
        viewModel.jumpToCut(forward: false)
        #expect(abs(player.currentTime - 12) < 0.05)
    }

    @Test func aTextMovesAndGrowsAStepAtATime() async throws {
        let (viewModel, _) = await makeViewModel()
        viewModel.perform(.addText(.title))
        let text = try #require(viewModel.edit.texts.first)
        viewModel.overlays.nudgeOverlay(.text(text.id), x: 0, y: -OverlaysViewModel.overlayStep)
        let moved = try #require(viewModel.edit.texts.first)
        #expect(abs(moved.center.y - (text.center.y - OverlaysViewModel.overlayStep)) < 0.000_1)
        #expect(moved.center.x == text.center.x)
        viewModel.overlays.resizeOverlay(.text(text.id), bigger: true)
        let bigger = try #require(viewModel.edit.texts.first)
        #expect(abs(bigger.size - text.size * OverlaysViewModel.overlayScaleStep) < 0.01)
        viewModel.undo()
        viewModel.undo()
        #expect(viewModel.edit.texts.first?.center == text.center)
        #expect(viewModel.edit.texts.first?.size == text.size)
    }

    @Test func aStepNeverLeavesTheFrame() async throws {
        let (viewModel, _) = await makeViewModel()
        viewModel.perform(.addText(.title))
        let text = try #require(viewModel.edit.texts.first)
        for _ in 0..<40 { viewModel.overlays.nudgeOverlay(.text(text.id), x: -OverlaysViewModel.overlayStep, y: 0) }
        #expect(viewModel.edit.texts.first?.center.x == 0)
    }

    // MARK: - The timeline's bars

    private static let musicTitle = "Quiet Hours"

    /// A music clip from 4 s to 10 s of the 20 s take.
    private func addMusic(to viewModel: QuickEditViewModel) throws -> UUID {
        let clip = MusicClip(fileName: "quiet.m4a", title: Self.musicTitle, fileDuration: 60, start: 4, length: 6)
        viewModel.changeEdit { $0.music = [clip] }
        return clip.id
    }

    private func span(_ viewModel: QuickEditViewModel, _ kind: TimelineGeometry.ItemKind, _ id: UUID) throws -> TimeSpan {
        try #require(viewModel.timelineBar(kind, id)).span
    }

    /// The bar starts (or ends) at `start` (`end`), within a hundredth.
    private func expect(
        _ kind: TimelineGeometry.ItemKind, _ id: UUID, in viewModel: QuickEditViewModel, start: TimeInterval? = nil, end: TimeInterval? = nil,
        _ comment: Comment? = nil, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let span = try span(viewModel, kind, id)
        if let start { #expect(abs(span.start - start) < 0.05, comment, sourceLocation: sourceLocation) }
        if let end { #expect(abs(span.end - end) < 0.05, comment, sourceLocation: sourceLocation) }
    }

    /// Every track out: each bar is its own element, named by what it is and says, track by track from the top.
    @Test func everyBarOfTheTracksShownIsReached() async throws {
        let (viewModel, _) = await makeViewModel()
        viewModel.perform(.addText(.title))
        // Nothing picked and no panel open: every track shows, as ▾ brings them out.
        viewModel.panel = nil
        viewModel.leaveToolbarContext()
        let music = try addMusic(to: viewModel)
        viewModel.tracks.isExpanded = true
        let bars = TimelineGeometry(viewModel.timelineInput(heightClass: .regular)).bars
        let musicBar = try #require(bars.first { $0.kind == .music })
        #expect(musicBar.id == music)
        #expect(musicBar.title == Self.musicTitle)
        #expect(abs(musicBar.span.start - 4) < 0.05 && abs(musicBar.span.end - 10) < 0.05)
        #expect(musicBar.label.contains(Self.musicTitle))
        #expect(musicBar.inputLabels.first == Self.musicTitle)
        let kinds = bars.map(\.kind)
        #expect(kinds.firstIndex(of: .text) ?? .max < kinds.firstIndex(of: .music) ?? -1, "the text's track is above the music's")
        // Activated, it is picked, as a tap picks it.
        viewModel.tapTimeline(.item(.music, music))
        #expect(viewModel.selection == .music(music))
        let picked = TimelineGeometry(viewModel.timelineInput(heightClass: .regular)).bars.first { $0.id == music }
        #expect(picked?.isSelected == true)
    }

    @Test func musicMovesAndTrimsWithoutAFinger() async throws {
        let (viewModel, player) = await makeViewModel()
        let music = try addMusic(to: viewModel)
        viewModel.move(.music, music, .later)
        try expect(.music, music, in: viewModel, start: 4.1)
        viewModel.undo()
        try expect(.music, music, in: viewModel, start: 4, "one move, one undo step")
        player.seek(to: 2)
        viewModel.move(.music, music, .toPlayhead)
        let moved = try span(viewModel, .music, music)
        #expect(abs(moved.start - 2) < 0.05 && abs(moved.duration - 6) < 0.05, "it moves whole")
        player.seek(to: 7)
        viewModel.move(.music, music, .endAtPlayhead)
        try expect(.music, music, in: viewModel, end: 7)
        player.seek(to: 3)
        viewModel.move(.music, music, .startAtPlayhead)
        let trimmed = try span(viewModel, .music, music)
        #expect(abs(trimmed.start - 3) < 0.05 && abs(trimmed.end - 7) < 0.05)
    }

    @Test func aVoiceOverMovesAndTrimsWithoutAFinger() async throws {
        let (viewModel, player) = await makeViewModel()
        let clip = VoiceOverClip(fileName: "voice.m4a", duration: 4, anchor: 2)
        viewModel.changeEdit { $0.voiceOvers = [clip] }
        player.seek(to: 5)
        viewModel.move(.voiceOver, clip.id, .toPlayhead)
        let moved = try span(viewModel, .voiceOver, clip.id)
        #expect(abs(moved.start - 5) < 0.05 && abs(moved.duration - 4) < 0.05)
        viewModel.move(.voiceOver, clip.id, .earlier)
        try expect(.voiceOver, clip.id, in: viewModel, start: 4.9)
        player.seek(to: 7)
        viewModel.move(.voiceOver, clip.id, .endAtPlayhead)
        try expect(.voiceOver, clip.id, in: viewModel, end: 7)
    }

    /// Starts and Ends −/+ work on the picked music too, as on a text.
    @Test func startsAndEndsNudgeThePickedMusic() async throws {
        let (viewModel, _) = await makeViewModel()
        let music = try addMusic(to: viewModel)
        viewModel.tapTimeline(.item(.music, music))
        viewModel.nudgeLayerEdge(.end, by: -0.1)
        try expect(.music, music, in: viewModel, end: 9.9)
        viewModel.nudgeLayerEdge(.start, by: 0.1)
        try expect(.music, music, in: viewModel, start: 4.1)
    }

    /// A locked bar keeps its place, as under a finger, and offers no moves.
    @Test func aLockedBarStays() async throws {
        let (viewModel, _) = await makeViewModel()
        let music = try addMusic(to: viewModel)
        viewModel.changeEdit { $0.lockedLayers.insert(music) }
        viewModel.move(.music, music, .later)
        try expect(.music, music, in: viewModel, start: 4)
        viewModel.tracks.isExpanded = true
        let bar = TimelineGeometry(viewModel.timelineInput(heightClass: .regular)).bars.first { $0.id == music }
        #expect(bar?.moves.isEmpty == true)
        #expect(bar?.value != nil, "it says it is locked")
    }

    // MARK: - Escape

    /// Escape steps back one layer at a time: full screen, the open panel, the picked item's tools, and then the editor leaves as
    /// Back does.
    @Test func escapeStepsBackOneLayerAtATime() async throws {
        let (viewModel, _) = await makeViewModel()
        let music = try addMusic(to: viewModel)
        viewModel.toggleFullScreen()
        #expect(viewModel.escape() == nil)
        #expect(!viewModel.isFullScreen)
        viewModel.panel = .adjust
        #expect(viewModel.panel == .adjust)
        #expect(viewModel.escape() == nil)
        #expect(viewModel.panel == nil)
        viewModel.tapTimeline(.item(.music, music))
        #expect(viewModel.toolbarContext == .music)
        #expect(viewModel.escape() == nil)
        #expect(viewModel.toolbarContext == .main)
        #expect(viewModel.escape() == .back)
    }
}
