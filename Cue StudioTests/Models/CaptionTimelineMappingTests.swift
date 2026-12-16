//
//  CaptionTimelineMappingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("Caption timeline boundaries")
struct CaptionTimelineMappingTests {
    @Test func segmentTimedLineIntersectingBothTrimEdgesIsClamped() {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        edit.captions = [CaptionCue(text: "kept", start: 1, end: 9)]
        edit.timeline.trimStart(to: 3)
        edit.timeline.trimEnd(to: 6)
        #expect(edit.editedCaptions.map(\.span) == [TimeSpan(start: 0, end: 3)])
        #expect(edit.editedCaptions[0].needsTimingReview)
        #expect(!edit.captions[0].needsTimingReview)
        #expect(edit.captions[0].span == TimeSpan(start: 1, end: 9))
    }

    @Test func aLineIsClippedSeparatelyOnEitherSideOfARemovedPiece() {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        edit.captions = [CaptionCue(text: "segment", start: 2, end: 8)]
        edit.timeline.removeEdited(4...6)
        #expect(edit.editedCaptions.map(\.span) == [TimeSpan(start: 2, end: 4), TimeSpan(start: 4, end: 6)])
        #expect(Set(edit.editedCaptions.map(\.id)).count == 2)
    }

    @Test func wordsCannotExtendBeyondTheRetainedAudioAtDoubleSpeed() {
        var edit = TakeEdit(sourceDuration: 5, aspect: .portrait)
        edit.captions = [CaptionCue(words: [CaptionWord(text: "word", start: 1, end: 3)])]
        edit.timeline.trimStart(to: 1.5)
        edit.timeline.trimEnd(to: 2.5)
        edit.timeline.setSpeed(2, forSegmentAt: 0)
        #expect(edit.editedCaptions[0].span == TimeSpan(start: 0, end: 0.5))
        #expect(edit.editedCaptions[0].words[0].start == 0)
        #expect(edit.editedCaptions[0].words[0].end == 0.5)
    }

    @Test func aSplitWithoutRemovalKeepsOneStableCaption() {
        var edit = TakeEdit(sourceDuration: 5, aspect: .portrait)
        edit.captions = [CaptionCue(words: [CaptionWord(text: "first", start: 1, end: 2), CaptionWord(text: "last", start: 2, end: 3)])]
        let before = edit.editedCaptions
        edit.timeline.split(atEdited: 2)
        #expect(edit.editedCaptions == before)
    }

    @Test func reorderingAndCopiesFollowTheirSourceAndHaveStableIdentities() {
        var edit = TakeEdit(sourceDuration: 6, aspect: .portrait)
        edit.captions = [CaptionCue(text: "first", start: 0.5, end: 1.5), CaptionCue(text: "last", start: 4.5, end: 5.5)]
        edit.timeline.split(atEdited: 3)
        edit.timeline.moveSegment(from: 1, to: 0)
        #expect(edit.editedCaptions.map(\.text) == ["last", "first"])
        #expect(edit.editedCaptions.map(\.start) == [1.5, 3.5])
        edit.timeline.duplicateSegment(id: edit.timeline.segments[0].id)
        let instances = edit.editedCaptions
        #expect(instances.map(\.text) == ["last", "last", "first"])
        #expect(Set(instances.map(\.id)).count == 3)
        #expect(instances == edit.editedCaptions)
    }

    /// The recognizer gave the last word of a line 0.11 s past the first of the next: both lines were drawn, one over the other
    /// (a creator, 16/12/2026).
    @Test func aLineLeavesAsTheNextOneComesIn() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.captions = [
            CaptionCue(words: [CaptionWord(text: "Aí", start: 13.6, end: 14), CaptionWord(text: "bom", start: 14, end: 14.61)]),
            CaptionCue(words: [CaptionWord(text: "ela", start: 14.5, end: 14.7), CaptionWord(text: "diz", start: 14.7, end: 15)]),
        ]
        let shown = edit.editedCaptions
        #expect(shown.map(\.span) == [TimeSpan(start: 13.6, end: 14.5), TimeSpan(start: 14.5, end: 15)])
        #expect(shown[0].words.last?.end == 14.5)
        #expect(shown.allSatisfy { $0.hasWordTiming })
        // What was heard stays as it was heard.
        #expect(edit.captions[0].end == 14.61)
    }

    @Test func linesThatStartTogetherShareTheTimeAndNoneIsLost() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.captions = [
            CaptionCue(text: "long", start: 1, end: 4), CaptionCue(text: "inside", start: 1.02, end: 1.1), CaptionCue(text: "after", start: 1.3, end: 3),
        ]
        let shown = edit.editedCaptions
        #expect(shown.map(\.text) == ["long", "inside", "after"])
        for (line, next) in zip(shown, shown.dropFirst()) { #expect(line.end <= next.start) }
        #expect(shown.allSatisfy { $0.end - $0.start >= CaptionCue.minimumDuration - 0.000_1 })
    }

    @Test func linesComeOneAtATimeAtAnySpeed() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.captions = [CaptionCue(text: "one", start: 1, end: 2.1), CaptionCue(text: "two", start: 2, end: 3)]
        edit.timeline.setSpeed(2, forSegmentAt: 0)
        #expect(edit.editedCaptions.map(\.span) == [TimeSpan(start: 0.5, end: 1), TimeSpan(start: 1, end: 1.5)])
    }

    @Test func anotherTakeNeverUsesTheMainTakesCaptions() {
        var edit = TakeEdit(sourceDuration: 4, aspect: .portrait)
        let source = UUID()
        var other = CaptionCue(text: "other", start: 1, end: 2)
        other.sourceID = source
        edit.captions = [CaptionCue(text: "main", start: 1, end: 2), other]
        edit.timeline.insertClip(source: source, duration: 3)
        #expect(edit.editedCaptions.map(\.start) == [1, 5])
        var manual = CaptionCue(text: "other take", start: 1, end: 2)
        manual.sourceID = source
        #expect(CaptionRevision.split(manual, beforeWord: 1)?.1.sourceID == source)
        var timed = CaptionCue(words: [CaptionWord(text: "other", start: 1, end: 1.4), CaptionWord(text: "take", start: 1.5, end: 2)])
        timed.sourceID = source
        #expect(CaptionRevision.split(timed, beforeWord: 1)?.1.sourceID == source)
    }
}
