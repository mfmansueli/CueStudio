//
//  RoomTonePlanTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where an export lays the room's sound under a cut (`RoomTonePlan`): only between two recordings, from each one's nearest pause.
@Suite("RoomTonePlan")
struct RoomTonePlanTests {
    private let part = UUID()

    /// The take (4 s) then a second part (4 s), with the pauses Clean up heard in each.
    private func edit(takePauses: [TimeSpan], partPauses: [TimeSpan]) -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 4, aspect: .portrait)
        var source = ClipSource(fileName: "part.mov", duration: 4, title: "Part 2")
        source.id = part
        edit.sources = [source]
        edit.timeline.insertClip(source: part, duration: 4)
        edit.suggestions = takePauses.map { CleanUpSuggestion(kind: .pause, span: $0, confidence: 0.9) }
            + partPauses.map { span in
                var pause = CleanUpSuggestion(kind: .pause, span: span, confidence: 0.9)
                pause.sourceID = part
                return pause
            }
        return edit
    }

    /// The first test of every stage: a take on its own has no cut between recordings.
    @Test func aWholeTakeHasNothing() {
        var edit = TakeEdit(sourceDuration: 4, aspect: .portrait)
        edit.suggestions = [CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 1, end: 2), confidence: 0.9)]
        #expect(RoomTonePlan.joins(in: edit).isEmpty)
    }

    @Test func eachSideUsesItsNearestPause() throws {
        let plan = edit(
            takePauses: [TimeSpan(start: 0.5, end: 1), TimeSpan(start: 3, end: 3.6)], partPauses: [TimeSpan(start: 0, end: 0.6)]
        )
        let join = try #require(RoomTonePlan.joins(in: plan).first)
        #expect(join.index == 1)
        #expect(abs(join.time - 4) < 0.000_1)
        #expect(join.before.recording == nil && join.after.recording == part)
        let before = try #require(join.before.quiet), after = try #require(join.after.quiet)
        #expect(abs(before.start - 3.05) < 0.000_1 && abs(before.end - 3.55) < 0.000_1)
        #expect(abs(after.start - 0.05) < 0.000_1 && abs(after.end - 0.55) < 0.000_1)
        #expect(join.before.edge == 4 && join.after.edge == 0)
    }

    /// A pause too short to be read (under 0.2 s once 0.05 s is kept from each word) leaves the sound to be searched.
    @Test func aSideWithNoPauseIsSearchedInTheSound() throws {
        let join = try #require(RoomTonePlan.joins(in: edit(takePauses: [TimeSpan(start: 3, end: 3.2)], partPauses: [])).first)
        #expect(join.before.quiet == nil && join.after.quiet == nil)
    }

    @Test func theQuietestMomentIsTheRoomOnlyWhenItIsQuiet() {
        let speech: [Float] = [0.5, 0.6, 0.4, 0.5, 0.6, 0.5, 0.5, 0.4, 0.6, 0.5]
        #expect(RoomTonePlan.quietest(in: speech, window: 3) == nil)
        let paused: [Float] = [0.5, 0.6, 0.05, 0.04, 0.05, 0.5, 0.5, 0.4, 0.6, 0.5]
        #expect(RoomTonePlan.quietest(in: paused, window: 3) == 2)
        #expect(RoomTonePlan.quietest(in: [0.1, 0.1], window: 3) == nil)
    }

    @Test func aTransitionKeepsTheDip() {
        var dissolve = edit(takePauses: [TimeSpan(start: 3, end: 3.6)], partPauses: [])
        let set = dissolve.timeline.setTransition(.dissolve, atJoin: 1)
        #expect(set)
        #expect(RoomTonePlan.joins(in: dissolve).isEmpty)
    }

    /// A pause cut out inside one recording has no dip, so it gets no room's sound.
    @Test func aCutInsideOneRecordingHasNone() {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        var pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 2.5, end: 3.5), confidence: 0.95, status: .removed)
        _ = edit.timeline.remove([pause])
        pause.removedSpan = pause.span
        edit.suggestions = [pause]
        #expect(RoomTonePlan.joins(in: edit).isEmpty)
    }
}
