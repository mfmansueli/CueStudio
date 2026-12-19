//
//  PauseCutSlideTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

/// Where an export cuts inside a pause (`PauseCutSlide`): the cut slides, both edges together, so the silence kept and everything
/// after the cut stay where they were.
@Suite("PauseCutSlide")
struct PauseCutSlideTests {
    /// A 10 s take whose pause from 2 s to 4 s (the words around it) has 2.5 s to 3.5 s cut out.
    private func edit(words: TimeSpan = TimeSpan(start: 2, end: 4)) -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        var pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 2.5, end: 3.5), confidence: 0.95, status: .removed)
        _ = edit.timeline.remove([pause])
        pause.span = words
        pause.removedSpan = TimeSpan(start: 2.5, end: 3.5)
        edit.suggestions = [pause]
        return edit
    }

    private func face(x: Double, eyes: Double = 0.3) -> JoinFace {
        JoinFace(box: CGRect(x: x, y: 0.4, width: 0.3, height: 0.4), yaw: 0, roll: 0, pitch: 0, leftEye: eyes, rightEye: eyes, mouth: 0)
    }

    /// The first test of every stage: a take with no cut has nothing to slide.
    @Test func aTakeWithNoCutHasNothing() {
        #expect(PauseCutSlide.rooms(in: TakeEdit(sourceDuration: 10, aspect: .portrait), frameRate: 30).isEmpty)
    }

    @Test func aCutSlidesWholeFramesWithinItsReach() throws {
        let room = try #require(PauseCutSlide.rooms(in: edit(), frameRate: 30).first)
        #expect(room.index == 1)
        #expect(room.offsets.count == 7)
        #expect(abs((room.offsets.first ?? 0) + 0.1) < 0.000_1 && abs((room.offsets.last ?? 0) - 0.1) < 0.000_1)
        #expect(room.offsets.contains(0))
    }

    /// The words around the pause bound it, `margin` away: a slid cut never lands on a word.
    @Test func theWordsBoundTheSlide() throws {
        // 0.1 s of silence each side, 0.05 s of it kept from the words: a frame either way.
        let room = try #require(PauseCutSlide.rooms(in: edit(words: TimeSpan(start: 2.4, end: 3.6)), frameRate: 30).first)
        #expect(room.offsets.count == 3)
        #expect((room.offsets.first ?? 0) >= -0.05 - 0.000_1)
        #expect((room.offsets.last ?? 0) <= 0.05 + 0.000_1)
    }

    @Test func theSlideWithTheMostAlikeFaceWins() throws {
        let room = try #require(PauseCutSlide.rooms(in: edit(), frameRate: 30).first)
        // The face stands still on both sides only two frames later than the cut.
        let ends = room.offsets.map { face(x: abs($0 - 2.0 / 30) < 0.001 ? 0.3 : 0.2) }
        let starts = room.offsets.map { face(x: abs($0 - 2.0 / 30) < 0.001 ? 0.3 : 0.45) }
        let slide = try #require(PauseCutSlide.best(in: room, ends: ends, starts: starts, usualEyes: 0.3))
        #expect(abs(slide - 2.0 / 30) < 0.000_1)
    }

    /// A pause with no face keeps today's cut.
    @Test func noFaceKeepsTheCut() throws {
        let room = try #require(PauseCutSlide.rooms(in: edit(), frameRate: 30).first)
        let none = [JoinFace?](repeating: nil, count: room.offsets.count)
        #expect(PauseCutSlide.best(in: room, ends: none, starts: none, usualEyes: 0.3) == nil)
    }

    /// Sliding keeps the silence and the length, and nothing after the cut moves; the join stays a pause cut.
    @Test func aSlideMovesNothingAfterTheCut() {
        let before = edit()
        for offset in [0.1, -0.1] {
            let slid = PauseCutSlide.applying([1: offset], to: before)
            #expect(abs(slid.timeline.segments[0].sourceEnd - (2.5 + offset)) < 0.000_1)
            #expect(abs(slid.timeline.segments[1].sourceStart - (3.5 + offset)) < 0.000_1)
            #expect(abs(slid.editedDuration - before.editedDuration) < 0.000_1)
            #expect(abs((slid.timeline.editedTime(forSource: 6) ?? 0) - (before.timeline.editedTime(forSource: 6) ?? 1)) < 0.000_1)
            #expect(PauseJoin.quietJoins(in: slid.timeline, suggestions: slid.suggestions) == [1])
            #expect(slid.suggestions[0].span == before.suggestions[0].span)
        }
    }
}
