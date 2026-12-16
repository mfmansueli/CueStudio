//
//  TimelineGeometryTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

@Suite("TimelineGeometry")
struct TimelineGeometryTests {
    private let first = UUID()
    private let second = UUID()
    private let text = UUID()
    private let caption = UUID()

    private func input(_ update: (inout TimelineGeometry.Input) -> Void = { _ in }) -> TimelineGeometry.Input {
        var input = TimelineGeometry.Input(duration: 21.6)
        input.clips = [
            TimelineGeometry.ClipInput(id: first, start: 0, duration: 10, sourceStart: 0, sourceEnd: 10, speed: 1, sourceID: nil),
            TimelineGeometry.ClipInput(id: second, start: 10, duration: 11.6, sourceStart: 10, sourceEnd: 21.6, speed: 1, sourceID: nil),
        ]
        update(&input)
        return input
    }

    // MARK: - Cuts

    @Test func aCutHasAMarkThatPicksIt() {
        let geometry = TimelineGeometry(input())
        #expect(geometry.joins.count == 1)
        let join = geometry.joins[0]
        #expect(join.id == second)
        #expect(join.transition == .hardCut)
        // In the middle of the cut, on the video track.
        #expect(abs(join.frame.midX - 440) < 0.001)
        #expect(geometry.hit(at: CGPoint(x: 440, y: join.frame.midY)) == .join(second))
        #expect(geometry.hit(at: CGPoint(x: 300, y: join.frame.midY)) == .clip(first))
    }

    /// Canvas 2 N1: with no clip picked a cut's mark is reached across 44 pt (no clip handles to share it with), never past the
    /// middle of a short clip beside it.
    @Test func withNoClipPickedACutsMarkIsReachedAcross44Points() {
        let geometry = TimelineGeometry(input())
        let join = geometry.joins[0]
        #expect(join.hitFrame.width == TimelineGeometry.joinReach)
        #expect(geometry.hit(at: CGPoint(x: 440 - 21, y: join.frame.midY)) == .join(second))
        #expect(geometry.hit(at: CGPoint(x: 440 + 21, y: join.frame.midY)) == .join(second))
        // A clip 0.7 s long (30.8 pt) beside it: the reach stays the handles' 32 pt.
        let short = TimelineGeometry(input { input in
            input.clips[0].duration = 0.7
            input.clips[1].start = 0.7
        })
        #expect(short.joins.first?.hitFrame.width == TimelineGeometry.handleReach)
    }

    @Test func aCutsMarkShowsItsTransitionAndHidesWhenAClipIsPicked() {
        let dissolved = TimelineGeometry(input { input in
            input.clips[1].transition = .dissolve
            input.selectedJoin = second
        })
        #expect(dissolved.joins.first?.transition == .dissolve)
        #expect(dissolved.joins.first?.isSelected == true)
        let picked = TimelineGeometry(input { $0.selection = .clip(first) })
        #expect(picked.joins.isEmpty)
        // Too short a clip beside it: no room for the mark.
        let short = TimelineGeometry(input { input in
            input.clips[0].duration = 0.4
            input.clips[1].start = 0.4
        })
        #expect(short.joins.isEmpty)
    }

    /// With a clip picked, the other cuts keep their marks (a tap opens Transitions, as in CapCut); only the picked clip's own
    /// edges lose them to its handles.
    @Test func otherCutsKeepTheirMarksWhileAClipIsPicked() {
        let third = UUID()
        let geometry = TimelineGeometry(input { input in
            input.clips[1].duration = 5.8
            input.clips.append(TimelineGeometry.ClipInput(
                id: third, start: 15.8, duration: 5.8, sourceStart: 15.8, sourceEnd: 21.6, speed: 1, sourceID: nil
            ))
            input.selection = .clip(first)
        })
        #expect(geometry.joins.map(\.id) == [third])
    }

    // MARK: - Lanes

    @Test func restingOrderIsVideoThenMediaTextCaptionsAndAudio() {
        let geometry = TimelineGeometry(input())
        #expect(geometry.lanes.map(\.lane) == [.main, .media, .text, .captions, .audio])
        let main = geometry.lane(.main)
        #expect(main?.y == 28)
        #expect(main?.height == 56)
        // Every track out, each as tall, 6 pt apart.
        #expect(geometry.lane(.media)?.height == 44)
        #expect(geometry.lane(.text)?.y == CGFloat(28 + 56 + 6 + 44 + 6))
        #expect(geometry.lane(.text)?.height == 44)
    }

    @Test func musicAndVoiceOverReplaceTheAudioShortcut() {
        let geometry = TimelineGeometry(input { input in
            input.music = [TimelineGeometry.ItemInput(id: UUID(), span: TimeSpan(start: 0, end: 21.6), label: "Morning loop")]
            input.voiceOvers = [TimelineGeometry.ItemInput(id: UUID(), span: TimeSpan(start: 2, end: 4), label: "Voice-over")]
        })
        #expect(geometry.lanes.map(\.lane) == [.main, .media, .text, .captions, .music, .voiceOver])
        #expect(!geometry.ghosts.contains { $0.target == .lane(.audio) })
    }

    @Test func aPanelBringsItsTrackUpAndShrinksTheVideo() {
        let geometry = TimelineGeometry(input { input in
            input.panelIsOpen = true
            input.focusedLane = .captions
        })
        #expect(geometry.lanes.map(\.lane) == [.captions, .main])
        #expect(geometry.lane(.captions)?.y == 22)
        #expect(geometry.lane(.captions)?.height == 40)
        #expect(geometry.lane(.main)?.height == 40)
        #expect(geometry.clips[0].waveformHeight == 10)
    }

    @Test func aPanelWithoutATrackKeepsTheVideoOnTop() {
        let geometry = TimelineGeometry(input { $0.panelIsOpen = true })
        #expect(geometry.lanes.first?.lane == .main)
        #expect(geometry.lane(.main)?.y == 22)
    }

    @Test func smallScreensGetSmallerTracks() {
        let geometry = TimelineGeometry(input { $0.heightClass = .veryCompact })
        #expect(geometry.lane(.main)?.height == 44)
        #expect(geometry.lane(.text)?.height == 36)
    }

    /// The picked item's track keeps its height: the ring, the handles and the lit strip show what's picked.
    @Test func theSelectedTrackKeepsItsHeight() {
        let geometry = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 0.2, end: 3.8), label: "5 comidas de SP")]
            input.selection = .text(text)
        })
        #expect(geometry.lane(.text)?.height == 44)
        #expect(geometry.lane(.text)?.height == geometry.lane(.captions)?.height)
    }

    // MARK: - Clips

    @Test func clipsSitEdgeToEdgeAtThePointsPerSecond() {
        let geometry = TimelineGeometry(input())
        #expect(geometry.contentWidth == 21.6 * 44)
        #expect(geometry.clips[0].frame.minX == 1)
        #expect(geometry.clips[0].frame.width == CGFloat(10 * 44 - 2))
        #expect(geometry.clips[1].frame.minX == CGFloat(10 * 44 + 1))
        #expect(geometry.clips[0].thumbnailHeight == CGFloat(56 - 14))
    }

    @Test func zoomScalesEverything() {
        let geometry = TimelineGeometry(input { $0.pointsPerSecond = 44 * 5 })
        #expect(geometry.contentWidth == 21.6 * 220)
        #expect(geometry.clips[1].frame.minX == CGFloat(10 * 220 + 1))
    }

    /// A picked cut is between clips: nothing dims, no lane rises, its mark shows picked.
    @Test func aPickedCutDimsNothing() {
        let geometry = TimelineGeometry(input { input in
            input.selection = .join(second)
            input.selectedJoin = second
        })
        #expect(geometry.clips.allSatisfy { !$0.isDimmed })
        #expect(geometry.handles.isEmpty)
        #expect(geometry.joins.first?.isSelected == true)
    }

    @Test func aPickedClipHasHandlesAndTheRestDims() {
        let geometry = TimelineGeometry(input { $0.selection = .clip(first) })
        #expect(geometry.clips[0].isSelected)
        #expect(!geometry.clips[0].isDimmed)
        #expect(geometry.clips[1].isDimmed)
        #expect(geometry.handles.count == 2)
        let start = geometry.handles[0]
        #expect(start.target == .clip(first, .start))
        #expect(start.frame.width == 16)
        #expect(start.hitFrame.width >= 32)
        // The reach grows into the picked clip: over the clip before, a finger finds only the handle it sees.
        #expect(start.hitFrame.minX == start.frame.minX)
    }

    /// Beside a picked clip's handle the clip before is its own: a touch there never reaches the handle. Inside the picked
    /// clip's edge the handle is still held.
    @Test func overTheNeighbourOnlyTheHandleItSeesIsThePickedClips() throws {
        let geometry = TimelineGeometry(input { $0.selection = .clip(second) })
        let start = try #require(geometry.handles.first { $0.target == .clip(second, .start) })
        let beside = CGPoint(x: start.frame.minX - 2, y: start.frame.midY)
        #expect(geometry.dragTarget(at: beside) == nil)
        #expect(geometry.hit(at: beside) == .clip(first))
        #expect(geometry.dragTarget(at: CGPoint(x: start.frame.maxX + 12, y: start.frame.midY))?.target == .clip(second, .start))
    }

    /// On a short picked clip the two handles reach its middle and never cross.
    @Test func aShortClipsHandlesMeetInItsMiddle() throws {
        let geometry = TimelineGeometry(input { input in
            input.pointsPerSecond = 2
            input.selection = .clip(first)
        })
        let start = try #require(geometry.handles.first { $0.target == .clip(first, .start) })
        let end = try #require(geometry.handles.first { $0.target == .clip(first, .end) })
        #expect(start.hitFrame.maxX <= end.hitFrame.minX)
        #expect(start.hitFrame.maxX == geometry.clips[0].frame.midX)
    }

    /// A locked text keeps its place: picked, it shows a lock and no handle or body to drag.
    @Test func aLockedItemHasNoHandles() {
        let text = UUID()
        let unlocked = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 2, end: 6), label: "Hi")]
            input.selection = .text(text)
        })
        #expect(unlocked.handles.count == 2)
        #expect(unlocked.bodies.count == 1)
        let locked = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 2, end: 6), label: "Hi", isLocked: true)]
            input.selection = .text(text)
        })
        #expect(locked.handles.isEmpty)
        #expect(locked.bodies.isEmpty)
        #expect(locked.items.first?.isLocked == true)
        #expect(locked.items.first?.isSelected == true)
    }

    @Test func coverBeforeTheStartAndAddAfterTheEnd() {
        let geometry = TimelineGeometry(input())
        #expect(geometry.coverFrame.maxX == -20)
        #expect(geometry.coverFrame.width == 50)
        #expect(geometry.addFrame.minX == geometry.contentWidth + 14)
    }

    // MARK: - Items

    @Test func itemsSitOnTheirTracksWithKeyframes() throws {
        let geometry = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 1, end: 4), label: "Title", keyframes: [1, 2.5])]
            input.captions = [TimelineGeometry.ItemInput(id: caption, span: TimeSpan(start: 5.2, end: 7.1), label: "Mas valem cada centavo.")]
        })
        let title = try #require(geometry.items.first { $0.id == text })
        #expect(title.frame.minX == 44)
        #expect(title.frame.minY == geometry.lane(.text)?.y)
        #expect(title.keyframeOffsets == [0, 1.5 * 44])
        let line = try #require(geometry.items.first { $0.id == caption })
        #expect(line.frame.minY == geometry.lane(.captions)?.y)
    }

    @Test func hiddenCaptionsLeaveAShortcut() {
        let geometry = TimelineGeometry(input { input in
            input.captions = [TimelineGeometry.ItemInput(id: caption, span: TimeSpan(start: 5.2, end: 7.1), label: "Line")]
            input.showsCaptions = false
        })
        #expect(!geometry.items.contains { $0.kind == .caption })
        #expect(geometry.ghosts.contains { $0.target == .lane(.captions) && $0.label == "Captions off" })
    }

    @Test func emptyTracksSayWhatATapDoes() {
        let geometry = TimelineGeometry(input())
        #expect(geometry.ghosts.map(\.target) == [.lane(.media), .lane(.text), .lane(.captions), .lane(.audio)])
        #expect(geometry.ghosts.map(\.label) == [
            "Tap to add a photo or video", "Tap to add text", "Tap to add captions", "Tap to add music or voice-over",
        ])
    }

    @Test func aTapOnATracksStripOrGutterOpensThatTrack() throws {
        let geometry = TimelineGeometry(input())
        let text = try #require(geometry.lane(.text))
        let captions = try #require(geometry.lane(.captions))
        // The gutter, the strip, and the right end of the strip.
        #expect(geometry.laneHit(atViewportX: 10, y: text.y + 4, viewportWidth: 402) == .lane(.text))
        #expect(geometry.laneHit(atViewportX: 200, y: captions.y + 4, viewportWidth: 402) == .lane(.captions))
        #expect(geometry.laneHit(atViewportX: 390, y: text.y + 4, viewportWidth: 402) == .lane(.text))
        // Past the strip, in the gap between tracks, and on the video track: nothing.
        #expect(geometry.laneHit(atViewportX: 398, y: text.y + 4, viewportWidth: 402) == nil)
        #expect(geometry.laneHit(atViewportX: 200, y: text.y + text.height + 4, viewportWidth: 402) == nil)
        #expect(geometry.laneHit(atViewportX: 200, y: (geometry.lane(.main)?.y ?? 0) + 4, viewportWidth: 402) == nil)
    }

    @Test func openToolsLightUpTheirTracks() {
        let geometry = TimelineGeometry(input { $0.activeLanes = [.music, .voiceOver, .audio] })
        #expect(geometry.input.activeLanes.contains(.audio))
        #expect(!geometry.input.activeLanes.contains(.text))
    }

    /// A picked voice-over trims by its handles and moves by its body, like a text.
    @Test func aPickedVoiceOverTrimsAndMoves() {
        let voice = UUID()
        let geometry = TimelineGeometry(input { input in
            input.voiceOvers = [TimelineGeometry.ItemInput(id: voice, span: TimeSpan(start: 2, end: 6), label: "Voice-over")]
            input.selection = .voiceOver(voice)
        })
        #expect(geometry.handles.map(\.target) == [.item(.voiceOver, voice, .start), .item(.voiceOver, voice, .end)])
        #expect(geometry.bodies.map(\.target) == [.move(.voiceOver, voice)])
    }

    @Test func aRecordingGrowsOnTheVoiceOverTrack() throws {
        let geometry = TimelineGeometry(input { $0.recording = TimeSpan(start: 3, end: 5) })
        #expect(geometry.lanes.contains { $0.lane == .voiceOver })
        let recording = try #require(geometry.items.first { $0.kind == .recording })
        #expect(recording.frame.width == 88)
    }

    // MARK: - Hits

    @Test func tapsHitInOrder() {
        let geometry = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 1, end: 4), label: "Title")]
            input.pauses = [TimelineGeometry.PauseInput(id: caption, span: TimeSpan(start: 4, end: 5), isMarked: true)]
        })
        let main = geometry.lane(.main)!
        #expect(geometry.hit(at: CGPoint(x: -40, y: main.y + 10)) == .cover)
        #expect(geometry.hit(at: CGPoint(x: 4.5 * 44, y: main.y + 10)) == .pause(caption))
        #expect(geometry.hit(at: CGPoint(x: 2 * 44, y: main.y + 10)) == .clip(first))
        #expect(geometry.hit(at: CGPoint(x: 2 * 44, y: geometry.lane(.text)!.y + 5)) == .item(.text, text))
        #expect(geometry.hit(at: CGPoint(x: 15 * 44, y: geometry.lane(.text)!.y + 5)) == nil)
    }

    /// The "+" is always in reach: near the right edge while the video goes on past it, after the last clip once that shows.
    @Test func theAddButtonStaysAtTheRightEdgeUntilTheVideoEnds() throws {
        let geometry = TimelineGeometry(input())
        let width: CGFloat = 393, held = width - TimelineGeometry.addTrailing - TimelineGeometry.addSize
        let start = try #require(geometry.addFrame(atOffsetX: -width / 2, viewportWidth: width))
        #expect(start.minX == held)
        #expect(start.minY == geometry.addFrame.minY)
        // The playhead at the end: the last clip ends in the middle, and the "+" comes right after it.
        let end = try #require(geometry.addFrame(atOffsetX: geometry.contentWidth - width / 2, viewportWidth: width))
        #expect(end.minX == width / 2 + TimelineGeometry.addGap)
        #expect(end.size == CGSize(width: TimelineGeometry.addSize, height: TimelineGeometry.addSize))
    }

    /// Inside the clips' frames, in their middle: centered on the whole track it ran over the waveform, between two bars (owner, 16/12/2026).
    @Test(arguments: [false, true])
    func theAddButtonSitsInTheMiddleOfTheFrames(withAPanelOpen: Bool) throws {
        let geometry = TimelineGeometry(input { $0.panelIsOpen = withAPanelOpen })
        let clip = try #require(geometry.clips.first)
        let frames = CGRect(x: clip.frame.minX, y: clip.frame.minY, width: clip.frame.width, height: clip.thumbnailHeight)
        #expect(geometry.addFrame.midY == frames.midY)
        #expect(geometry.addFrame.minY >= frames.minY && geometry.addFrame.maxY <= frames.maxY)
    }

    /// The last clip's end handle, right before the "+", shows outside its square: there the handle takes the finger, not the 44 pt around "+".
    @Test func theLastClipsEndHandleShowsBesideTheAddButton() throws {
        let geometry = TimelineGeometry(input { $0.selection = .clip(second) })
        let end = try #require(geometry.handles.last)
        #expect(end.target == .clip(second, .end))
        #expect(end.frame.minX < geometry.addFrame.minX - 8, "most of the tab is outside the +")
        #expect(geometry.showsHandle(at: CGPoint(x: geometry.addFrame.minX - 4, y: geometry.addFrame.midY)))
        #expect(!geometry.showsHandle(at: CGPoint(x: geometry.addFrame.midX, y: geometry.addFrame.midY)))
        #expect(!geometry.showsHandle(at: CGPoint(x: end.frame.minX - 4, y: geometry.addFrame.midY)), "only where it shows")
    }

    /// Out of the way while something is worked on: with a panel open or a voice-over recording it keeps to the end of the video.
    @Test func theAddButtonKeepsToTheEndWhileAPanelIsOpenOrAVoiceRecords() throws {
        let width: CGFloat = 393
        for geometry in [
            TimelineGeometry(input { $0.panelIsOpen = true }), TimelineGeometry(input { $0.recording = TimeSpan(start: 3, end: 5) }),
        ] {
            let frame = try #require(geometry.addFrame(atOffsetX: -width / 2, viewportWidth: width))
            #expect(frame.minX == geometry.contentWidth + TimelineGeometry.addGap + width / 2)
            #expect(frame.minX > width)
        }
    }

    @Test func handlesComeFirst() throws {
        let geometry = TimelineGeometry(input { $0.selection = .clip(second) })
        let end = try #require(geometry.handles.last)
        #expect(geometry.handle(at: CGPoint(x: end.frame.midX, y: end.frame.midY))?.target == .clip(second, .end))
        #expect(geometry.handle(at: CGPoint(x: 5 * 44, y: end.frame.midY)) == nil)
    }

    @Test func aDragTakesATrimHandleBeforeThePickedItemsBody() throws {
        let geometry = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 1, end: 4), label: "Title")]
            input.selection = .text(text)
        })
        let lane = try #require(geometry.lane(.text))
        let y = lane.y + lane.height / 2
        // The start handle sits just before the bar, the end one just after; the body in between moves it.
        #expect(geometry.dragTarget(at: CGPoint(x: 1 * 44 - 4, y: y))?.target == .item(.text, text, .start))
        #expect(geometry.dragTarget(at: CGPoint(x: 2.5 * 44, y: y))?.target == .move(.text, text))
        #expect(geometry.dragTarget(at: CGPoint(x: 4 * 44 + 2, y: y))?.target == .item(.text, text, .end))
        // A tap is still a tap: the body is not a handle.
        #expect(geometry.handle(at: CGPoint(x: 2.5 * 44, y: y)) == nil)
        #expect(geometry.bodies.map(\.target) == [.move(.text, text)])
    }

    @Test func onlyThePickedItemsBodyCanBeDragged() throws {
        let other = UUID()
        let geometry = TimelineGeometry(input { input in
            input.texts = [
                TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 1, end: 4), label: "Title"),
                TimelineGeometry.ItemInput(id: other, span: TimeSpan(start: 8, end: 11), label: "Subtitle"),
            ]
            input.selection = .text(text)
        })
        let lane = try #require(geometry.lane(.text))
        #expect(geometry.dragTarget(at: CGPoint(x: 9.5 * 44, y: lane.y + lane.height / 2)) == nil)
        // Nothing picked: no body at all.
        let none = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 1, end: 4), label: "Title")]
        })
        #expect(none.bodies.isEmpty)
        #expect(none.dragTarget(at: CGPoint(x: 2.5 * 44, y: lane.y + lane.height / 2)) == nil)
    }

    @Test func aPickedMusicClipTrimsByItsHandlesAndMovesByItsBody() throws {
        let music = UUID()
        let geometry = TimelineGeometry(input { input in
            input.music = [TimelineGeometry.ItemInput(id: music, span: TimeSpan(start: 2, end: 12), label: "Morning loop")]
            input.selection = .music(music)
        })
        #expect(geometry.handles.map(\.target) == [.item(.music, music, .start), .item(.music, music, .end)])
        #expect(geometry.bodies.map(\.target) == [.move(.music, music)])
        // A locked one keeps its place.
        let locked = TimelineGeometry(input { input in
            input.music = [TimelineGeometry.ItemInput(id: music, span: TimeSpan(start: 2, end: 12), label: "Morning loop", isLocked: true)]
            input.selection = .music(music)
        })
        #expect(locked.handles.isEmpty && locked.bodies.isEmpty)
    }

    // MARK: - Snapping

    @Test func snapTimesAreCutsEdgesAndKeyframes() {
        let geometry = TimelineGeometry(input { input in
            input.texts = [TimelineGeometry.ItemInput(id: text, span: TimeSpan(start: 1, end: 4), label: "Title", keyframes: [2.5])]
            input.captions = [TimelineGeometry.ItemInput(id: caption, span: TimeSpan(start: 5.2, end: 7.1), label: "Line")]
        })
        #expect(geometry.snapTimes == [0, 1, 2.5, 4, 5.2, 7.1, 10, 21.6])
    }

    /// Photos and videos, music and voice-overs are edges a handle sticks to too.
    @Test func snapTimesTakeTheAudioAndMediaEdges() {
        let geometry = TimelineGeometry(input { input in
            input.media = [TimelineGeometry.ItemInput(id: UUID(), span: TimeSpan(start: 3, end: 5), label: "Photo")]
            input.music = [TimelineGeometry.ItemInput(id: UUID(), span: TimeSpan(start: 6, end: 12), label: "Morning loop")]
            input.voiceOvers = [TimelineGeometry.ItemInput(id: UUID(), span: TimeSpan(start: 13, end: 15), label: "Voice-over")]
        })
        #expect(geometry.snapTimes == [0, 3, 5, 6, 10, 12, 13, 15, 21.6])
    }
}
