//
//  TakeEditInsertClipsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Several recordings put in an edit at once, each where it belongs.
@Suite("TakeEdit: clips put in at once")
struct TakeEditInsertClipsTests {
    private func clip(_ title: String, duration: TimeInterval = 10, at index: Int = .max) -> ClipInsertion {
        ClipInsertion(source: ClipSource(fileName: "\(title).mov", duration: duration, title: title), index: index)
    }

    /// What plays, in order: the recording's title, "take" for the take's own.
    private func order(_ edit: TakeEdit) -> [String] {
        edit.timeline.segments.map { segment in
            edit.sources.first { $0.id == segment.sourceID }?.title ?? "take"
        }
    }

    @Test func withoutAnIndexTheyGoToTheEndInTheOrderGiven() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        let ids = edit.insertClips([clip("B"), clip("C"), clip("D")])
        #expect(order(edit) == ["take", "B", "C", "D"])
        #expect(ids == edit.timeline.segments.dropFirst().map(\.id))
        #expect(edit.editedDuration == 50)
        #expect(edit.timeline.isArranged)
    }

    @Test func eachGoesWhereItsIndexSaysInTheEditAsItWas() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.timeline.split(atEdited: 10)
        let ids = edit.insertClips([clip("last"), clip("middle", at: 1), clip("first", at: 0), clip("middle too", at: 1)])
        #expect(order(edit) == ["first", "take", "middle", "middle too", "take", "last"])
        // Handed back in the order asked, not in the order they play.
        let titles = ids.map { id in edit.timeline.segments.first { $0.id == id }?.sourceID }
            .map { source in edit.sources.first { $0.id == source }?.title }
        #expect(titles == ["last", "middle", "first", "middle too"])
    }

    @Test func oneTooShortIsLeftOutAndLeavesNothingBehind() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        let short = clip("short", duration: EditTimeline.minimumDuration / 2)
        let ids = edit.insertClips([clip("B"), short, clip("C")])
        #expect(order(edit) == ["take", "B", "C"])
        #expect(ids[0] != nil && ids[1] == nil && ids[2] != nil)
        #expect(edit.sources.map(\.title) == ["B", "C"])
    }

    @Test func nothingToPutInLeavesTheEditAsItWas() {
        let before = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var edit = before
        #expect(edit.insertClips([]).isEmpty)
        #expect(edit.insertClips([clip("short", duration: 0)]) == [nil])
        #expect(edit == before)
        #expect(!edit.timeline.isArranged)
    }

    /// A text keeps the words it is on when a recording goes in before them.
    @Test func whatIsLaidOnAClipStaysOnIt() throws {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.texts = [TextOverlay(role: .title, look: TextLook(), preset: nil, span: TimeSpan(start: 5, end: 8))]
        edit.insertClips([clip("B", at: 0)])
        let text = try #require(edit.texts.first)
        #expect(text.clipAnchor?.segmentID == edit.timeline.segments[1].id)
        #expect(edit.timeline.editedStart(ofSegmentAt: 1) == 10)
    }

    @Test func eachKeepsItsOwnBackground() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var blurred = clip("B")
        blurred.background.style = .blur
        let plain = clip("C")
        edit.insertClips([blurred, plain])
        #expect(edit.background(for: blurred.source.id)?.style == .blur)
        #expect(edit.background(for: plain.source.id) == nil)
        #expect(edit.background(for: nil) == nil)
    }

    @Test func onlyTheAskedPartPlays() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var part = clip("B")
        part.part = TimeSpan(start: 2, end: 6)
        edit.insertClips([part])
        #expect(edit.timeline.segments.last?.span == TimeSpan(start: 2, end: 6))
        #expect(edit.editedDuration == 24)
    }
}
