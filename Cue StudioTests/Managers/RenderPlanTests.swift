//
//  RenderPlanTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

/// What a drawing reads (`RenderPlan`), and the preview's item built again exactly when what it plays changes
/// (`RenderPlan.Item`): every part of a clip that changes the picture or the sound is in the item, so a new part of
/// `EditSegment` fails here until the plan reads it (or it is listed as not changing the item).
@MainActor
@Suite("The render plan, and the preview's item following every clip setting")
struct RenderPlanTests {
    /// Parts of a clip the item never depends on: a split gives new identities to the same picture.
    /// `punchesInOnCut` plays nothing alone: it marks a zoom Punch in on cuts put on the timeline drawn (never saved), and the zoom
    /// it marks carries it into the plan (`CutZoomTests.thePreviewRebuildsForIt`, `itIsDrawnNeverSaved`).
    private static let notPlayed: Set<String> = ["id", "punchesInOnCut"]

    /// How each part of the clip in the middle (the third) is changed here.
    private static let changes: [String: (inout EditSegment) -> Void] = [
        "sourceStart": { $0.sourceStart = 3 },
        "sourceEnd": { $0.sourceEnd = 7 },
        "transitionIn": { $0.transitionIn = .push },
        "transitionDuration": { $0.transitionDuration = 0.8 },
        "speed": { $0.speed = 2 },
        "speedCurve": { $0.speedCurve = SpeedCurve(points: [.init(position: 0, speed: 0.5), .init(position: 1, speed: 2)]) },
        "sourceID": { $0.sourceID = UUID() },
        "zoom": { $0.zoom = .pushIn },
        "zoomAmount": { $0.zoomAmount = 0.9 },
        "volume": { $0.volume = 0.5 },
        "isMuted": { $0.isMuted = true },
        "keepsPitch": { $0.keepsPitch = false },
        "look": { segment in
            var look = ClipLook()
            look.filter = .cinema
            segment.look = look
        },
        "stabilization": { $0.stabilization = .strong },
        "quarterTurns": { $0.quarterTurns = 1 },
        "isMirrored": { $0.isMirrored = true },
        "crop": { $0.crop = ClipCrop(CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)) },
        "animationIn": { $0.animationIn = ClipAnimation(style: .fade) },
        "animationOut": { $0.animationOut = ClipAnimation(style: .zoom) },
        "soundFadeIn": { $0.soundFadeIn = 1 },
        "soundFadeOut": { $0.soundFadeOut = 1 },
        "voiceEffect": { $0.voiceEffect = VoiceEffectSetting(effect: .robot) },
    ]

    @Test func everyPartOfAClipIsReadOrListed() {
        let parts = Set(Mirror(reflecting: Self.montage().timeline.segments[2]).children.compactMap(\.label))
        #expect(parts == Set(Self.changes.keys).union(Self.notPlayed), "A part of EditSegment isn't in ItemKey's tests")
    }

    @Test func changingAnyPartOfAClipMakesANewItem() throws {
        let edit = Self.montage()
        let before = Self.item(edit)
        for (part, change) in Self.changes {
            var changed = edit
            var segment = changed.timeline.segments[2]
            change(&segment)
            let replaced = changed.timeline.replaceSegment(segment)
            try #require(replaced)
            #expect(Self.item(changed) != before, "Changing \(part) left the preview playing the old clip")
        }
    }

    @Test func swappingClipsOfTheSameSecondsOfOtherRecordingsMakesANewItem() {
        var edit = Self.montage()
        let before = Self.item(edit)
        _ = edit.timeline.moveSegment(from: 2, to: 3)
        #expect(edit.timeline.segments.map(\.span) == Self.montage().timeline.segments.map(\.span))
        #expect(Self.item(edit) != before)
    }

    /// A trim usually only moves the window the item plays (the handles scrub without a rebuild), but a zoomed first clip's
    /// zoom runs over the clip as made, so trimming it is a new item; and the transitions are measured on the edit as made.
    @Test func trimmingAZoomedFirstClipMakesANewItemAndAPlainOneDoesnt() throws {
        var plain = TakeEdit(sourceDuration: 20, aspect: .portrait)
        let before = Self.item(plain)
        plain.timeline.trimStart(to: 2)
        #expect(Self.item(plain) == before)
        var zoomed = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var clip = try #require(zoomed.timeline.segments.first)
        clip.zoom = .pushIn
        _ = zoomed.timeline.replaceSegment(clip)
        let zoomedBefore = Self.item(zoomed)
        zoomed.timeline.trimStart(to: 2)
        #expect(Self.item(zoomed) != zoomedBefore)
    }

    /// Trimming the start only moves the window the item plays, even under a filter with grain (grain is noise: counted from an
    /// earlier start it looks the same, and a dragged handle mustn't rebuild the item at every move).
    @Test func trimmingTheStartUnderAGrainyFilterOnlyMovesTheWindow() {
        var grainy = TakeEdit(sourceDuration: 20, aspect: .portrait)
        grainy.filter = .warmFilm
        let before = Self.item(grainy)
        grainy.timeline.trimStart(to: 2)
        #expect(Self.item(grainy) == before)
    }

    /// The preview draws the edit grown to the whole recording and plays it from where the edit starts; an export draws the
    /// edit as it is, from its start, with music over all of it.
    @Test func thePreviewGrowsTheEditAndTheExportDrawsItAsItIs() throws {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.timeline.trimStart(to: 3)
        edit.timeline.trimEnd(to: 15)
        let preview = RenderPlan(edit, purpose: .editorPreview(rendersCurveSound: true))
        #expect(preview.drawn.timeline.segments.first?.sourceStart == 0)
        #expect(preview.drawn.timeline.segments.last?.sourceEnd == 20)
        #expect(preview.leadIn == 3)
        #expect(preview.window == TimeSpan(start: 3, end: 15))
        let export = RenderPlan(edit, purpose: .export(burnsInCaptions: true, shortSide: nil, frameRate: nil))
        #expect(export.drawn == edit)
        #expect(export.leadIn == 0)
        #expect(export.window == nil)
    }

    /// A voice-over on the take's 0.5 s, with the start trimmed to 3 s: the export plays it whole from where the edit picks up
    /// (0 s), so the preview plays it from where the edit starts in the drawing, never 2.5 s into what it says.
    @Test func aVoiceOverWhoseMomentWasTrimmedOffPlaysFromItsStartInThePreview() throws {
        let edit = Self.trimmedOffVoiceOver()
        let made = try #require(edit.voiceOvers[0].editedSpan(in: edit.timeline))
        #expect(made == TimeSpan(start: 0, end: 4))
        let preview = RenderPlan(edit, purpose: .editorPreview(rendersCurveSound: false))
        let shown = try #require(preview.voiceOvers.first ?? nil)
        #expect(abs(shown.start - (preview.leadIn + made.start)) < 0.000_1)
        #expect(abs(shown.start - 3) < 0.000_1)
        #expect(abs(shown.duration - made.duration) < 0.000_1)
        // Music goes down under it where the preview plays it.
        let window = try #require(preview.window)
        let spoken = SpokenSpans(edit: preview.drawn, voiceOvers: preview.voiceOvers, speech: VoiceActivity(), window: window)
        #expect(spoken.spans.count == 1)
        #expect(abs((spoken.spans.first?.start ?? -1) - 3) < 0.000_1)
        // The export places it as it always has.
        let export = RenderPlan(edit, purpose: .export(burnsInCaptions: true, shortSide: nil, frameRate: nil))
        #expect(export.voiceOvers == [made])
    }

    /// Dragging the start handle moves a voice-over whose moment was trimmed off, so it is a new item; one the handle doesn't
    /// reach stays where it is, and so does the item.
    @Test func trimmingOverATrimmedOffVoiceOverMakesANewItemAndALaterOneDoesnt() {
        var edit = Self.trimmedOffVoiceOver()
        let before = Self.item(edit)
        edit.timeline.trimStart(to: 2)
        #expect(Self.item(edit) != before)
        var later = TakeEdit(sourceDuration: 10, aspect: .portrait)
        later.voiceOvers = [VoiceOverClip(fileName: "narration.m4a", duration: 4, anchor: 5)]
        let laterBefore = Self.item(later)
        later.timeline.trimStart(to: 3)
        #expect(Self.item(later) == laterBefore)
    }

    /// A line "Hello there friend" with the start trimmed to 3 s, inside "there": the export keeps the words whose middle is in
    /// the edit ("there friend", from 0 s), and the preview shows the same words, `leadIn` later, never "Hello".
    @Test func aCaptionLineCutByTheStartHandleShowsTheExportsWordsInThePreview() {
        let edit = Self.lineCutByTheStart()
        let written = edit.shownCaptions.main
        #expect(written.map(\.text) == ["there friend"])
        let preview = RenderPlan(edit, purpose: .editorPreview(rendersCurveSound: false))
        #expect(preview.captions.map(\.text) == written.map(\.text))
        #expect(preview.captions.map(\.id) == written.map(\.id))
        for (shown, line) in zip(preview.captions, written) {
            #expect(abs(shown.start - (preview.leadIn + line.start)) < 0.000_1)
            #expect(abs(shown.end - (preview.leadIn + line.end)) < 0.000_1)
            #expect(shown.words.map(\.text) == line.words.map(\.text))
            for (word, writtenWord) in zip(shown.words, line.words) {
                #expect(abs(word.start - (preview.leadIn + writtenWord.start)) < 0.000_1)
                #expect(abs(word.end - (preview.leadIn + writtenWord.end)) < 0.000_1)
            }
        }
        #expect(abs((preview.captions.first?.start ?? -1) - 3) < 0.000_1)
        #expect(preview.secondCaptions.isEmpty)
        // The export draws the edit's own lines, as it always has.
        let export = RenderPlan(edit, purpose: .export(burnsInCaptions: true, shortSide: nil, frameRate: nil))
        #expect(export.captions == written)
    }

    /// Dragging the start handle through a captioned line changes the words it shows, so it is a new item; a trim that cuts no
    /// line leaves the item as it is.
    @Test func trimmingThroughACaptionedLineMakesANewItemAndALaterOneDoesnt() {
        var edit = Self.lineCutByTheStart()
        let before = Self.item(edit)
        edit.timeline.trimStart(to: 2.8)
        #expect(Self.item(edit) != before)
        var later = TakeEdit(sourceDuration: 10, aspect: .portrait)
        later.showsCaptions = true
        later.captions = [CaptionCue(words: [CaptionWord(text: "Later", start: 5, end: 5.4), CaptionWord(text: "on", start: 5.5, end: 6)])]
        let laterBefore = Self.item(later)
        later.timeline.trimStart(to: 3)
        #expect(Self.item(later) == laterBefore)
    }

    /// A clip trimmed to play 3 s to 15 s, its sound fading in and out over 1 s: the preview fades it where the edit starts and
    /// ends in the drawing, as the export does from 0 s and to its end.
    @Test func aTrimmedClipsSoundFadesWhereThePreviewPlaysTheEdit() throws {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.timeline.trimStart(to: 3)
        edit.timeline.trimEnd(to: 15)
        var clip = try #require(edit.timeline.segments.first)
        clip.soundFadeIn = 1
        clip.soundFadeOut = 1
        _ = edit.timeline.replaceSegment(clip)
        let export = RenderPlan(edit, purpose: .export(burnsInCaptions: true, shortSide: nil, frameRate: nil))
        #expect(export.soundLevels == EditedComposition.levels(for: edit.timeline) { _ in true })
        let preview = RenderPlan(edit, purpose: .editorPreview(rendersCurveSound: true))
        let ramps = preview.soundLevels.filter { $0.duration > 0 }
        #expect(ramps.count == 2)
        #expect(abs((ramps.first?.start ?? -1) - 3) < 0.000_1 && ramps.first?.fromVolume == 0)
        #expect(abs((ramps.last.map { $0.start + $0.duration } ?? -1) - 15) < 0.000_1 && ramps.last?.toVolume == 0)
    }

    /// A Fade over a cut after a 1 s first clip: the preview dips the sound as long as the picture goes dark, as the export does,
    /// never as if the clip were as long as the drawing grows it.
    @Test func aFadesSoundDipIsAsLongAsItsPictureInThePreview() throws {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.timeline.split(atEdited: 10)
        _ = edit.timeline.setTransition(.fade, atJoin: 1)
        _ = edit.timeline.setTransitionDuration(2, atJoin: 1)
        edit.timeline.trimStart(to: 9)
        let preview = RenderPlan(edit, purpose: .editorPreview(rendersCurveSound: true))
        let window = try #require(preview.transitions.first)
        let falls = preview.soundLevels.filter { $0.duration > 0 && $0.toVolume == 0 }
        let fall = try #require(falls.first)
        #expect(falls.count == 1)
        #expect(abs(fall.duration - window.halfDuration) < 0.000_1)
        #expect(abs(fall.start + fall.duration - window.cut) < 0.000_1)
    }

    /// Trimming the start of a clip that fades its sound in moves the fade, so it is a new item.
    @Test func trimmingAFirstClipThatFadesInMakesANewItem() throws {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var clip = try #require(edit.timeline.segments.first)
        clip.soundFadeIn = 1
        _ = edit.timeline.replaceSegment(clip)
        let before = Self.item(edit)
        edit.timeline.trimStart(to: 2)
        #expect(Self.item(edit) != before)
    }

    /// A 10 s take with a 4 s voice-over on its 0.5 s, and the start trimmed to 3 s.
    private static func trimmedOffVoiceOver() -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        edit.voiceOvers = [VoiceOverClip(fileName: "narration.m4a", duration: 4, anchor: 0.5)]
        edit.timeline.trimStart(to: 3)
        return edit
    }

    /// A 10 s take with captions shown, one line timed word by word from 2.5 s to 3.6 s, and the start trimmed to 3 s.
    private static func lineCutByTheStart() -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        edit.showsCaptions = true
        let line = CaptionCue(words: [
            CaptionWord(text: "Hello", start: 2.5, end: 2.9),
            CaptionWord(text: "there", start: 2.95, end: 3.2),
            CaptionWord(text: "friend", start: 3.25, end: 3.6),
        ])
        edit.captions = [line]
        edit.timeline.trimStart(to: 3)
        return edit
    }

    /// The take, then the same seconds (2 to 8, with room around them for a transition) of three other recordings; the
    /// third clip, the one changed, comes in with a dissolve.
    private static func montage() -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        for title in ["Walk", "Talk", "Run"] {
            let source = ClipSource(fileName: "\(title).mov", duration: 10, title: title)
            edit.sources.append(source)
            edit.timeline.insertClip(source: source.id, duration: 10, span: TimeSpan(start: 2, end: 8))
        }
        _ = edit.timeline.setTransition(.dissolve, atJoin: 2)
        return edit
    }

    private static func item(_ edit: TakeEdit) -> RenderPlan.Item {
        RenderPlan(edit, purpose: .editorPreview(rendersCurveSound: true)).item
    }
}
