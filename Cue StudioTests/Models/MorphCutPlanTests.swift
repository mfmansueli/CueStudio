//
//  MorphCutPlanTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Cue_Studio

/// Which cuts an export may morph (`MorphCutPlan`): only a pause cut out inside one recording, with silence kept on both sides for the
/// six frames it replaces, the same clip on both sides, and at most 1080p.
@Suite("MorphCutPlan")
struct MorphCutPlanTests {
    /// A 10 s take with the pause `heard` (a quiet stretch) of which `removed` is cut out.
    private func edit(heard: TimeSpan, removed: TimeSpan, kind: CleanUpKind = .pause) -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 10, aspect: .portrait)
        var pause = CleanUpSuggestion(kind: kind, span: removed, confidence: 0.95, status: .removed)
        _ = edit.timeline.remove([pause])
        pause.span = heard
        pause.removedSpan = removed
        edit.suggestions = [pause]
        return edit
    }

    private func joins(_ edit: TakeEdit, shortSide: Double = 1080) -> [MorphCutPlan.Join] {
        MorphCutPlan.joins(in: edit, frameRate: 30, shortSide: { _ in shortSide })
    }

    /// The first test of every stage: a take with no cut has nothing to morph.
    @Test func aTakeWithNoCutHasNothing() {
        #expect(joins(TakeEdit(sourceDuration: 10, aspect: .portrait)).isEmpty)
    }

    @Test func aPauseWithSilenceLeftOnBothSidesMorphsSixFramesAroundTheCut() throws {
        let edit = edit(heard: TimeSpan(start: 2, end: 4), removed: TimeSpan(start: 2.5, end: 3.5))
        let join = try #require(joins(edit).first)
        #expect(join.index == 1)
        #expect(join.recording == nil)
        // The cut plays at 2.5 s (frame 75): frames 72 to 77 are made, from the frames at 71 (2.367 s) and 78 (3.6 s of the take).
        #expect(join.frames == 72..<78)
        #expect(abs(join.before - (2.5 - 4.0 / 30)) < 0.000_1)
        #expect(abs(join.after - 3.6) < 0.000_1)
    }

    @Test func tooLittleSilenceKeepsThePlainCut() {
        #expect(joins(edit(heard: TimeSpan(start: 2.45, end: 4), removed: TimeSpan(start: 2.5, end: 3.5))).isEmpty)
        #expect(joins(edit(heard: TimeSpan(start: 2, end: 3.55), removed: TimeSpan(start: 2.5, end: 3.5))).isEmpty)
    }

    /// The words measured around the pause bound the silence, not the quiet as heard.
    @Test func theWordsAroundThePauseBoundIt() {
        var edit = edit(heard: TimeSpan(start: 2, end: 4), removed: TimeSpan(start: 2.5, end: 3.5))
        edit.suggestions[0].wordsAround = TimeSpan(start: 2.45, end: 4)
        #expect(joins(edit).isEmpty)
    }

    @Test func aCutAfterAWordIsNotAPause() {
        #expect(joins(edit(heard: TimeSpan(start: 2, end: 4), removed: TimeSpan(start: 2.5, end: 3.5), kind: .filler)).isEmpty)
    }

    @Test func aboveTenEightyThereIsNoMorph() {
        #expect(joins(edit(heard: TimeSpan(start: 2, end: 4), removed: TimeSpan(start: 2.5, end: 3.5)), shortSide: 2160).isEmpty)
    }

    @Test func aTransitionOrAPunchInAtTheCutKeepsIt() {
        var dissolve = edit(heard: TimeSpan(start: 2, end: 4), removed: TimeSpan(start: 2.5, end: 3.5))
        let dissolved = dissolve.timeline.setTransition(.dissolve, atJoin: 1)
        #expect(dissolved)
        #expect(joins(dissolve).isEmpty)
        var punch = edit(heard: TimeSpan(start: 2, end: 4), removed: TimeSpan(start: 2.5, end: 3.5))
        var punched = punch.timeline.segments[1]
        punched.punchesInOnCut = true
        let replaced = punch.timeline.replaceSegment(punched)
        #expect(replaced)
        #expect(joins(punch).isEmpty)
    }

    @Test func aTakeStoredSidewaysTurnsUpright() {
        #expect(MorphCutPlan.orientation(of: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)) == .right)
        #expect(MorphCutPlan.orientation(of: .identity) == .up)
        // The box Vision gives in the upright picture, read in the frame as stored (turned a quarter).
        let stored = MorphCutPlan.storedBox(CGRect(x: 0.1, y: 0.6, width: 0.2, height: 0.3), orientation: .right)
        #expect(abs(stored.minX - 0.1) < 0.000_1 && abs(stored.minY - 0.7) < 0.000_1)
        #expect(abs(stored.width - 0.3) < 0.000_1 && abs(stored.height - 0.2) < 0.000_1)
    }

    /// A front camera can store its frames mirrored and sideways: Vision is told so, or it finds no face.
    @Test func aMirroredTakeTurnsUpright() {
        #expect(MorphCutPlan.orientation(of: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)) == .leftMirrored)
        let stored = MorphCutPlan.storedBox(CGRect(x: 0.1, y: 0.6, width: 0.2, height: 0.3), orientation: .leftMirrored)
        #expect(abs(stored.minX - 0.1) < 0.000_1 && abs(stored.minY - 0.1) < 0.000_1)
        #expect(abs(stored.width - 0.3) < 0.000_1 && abs(stored.height - 0.2) < 0.000_1)
    }
}
