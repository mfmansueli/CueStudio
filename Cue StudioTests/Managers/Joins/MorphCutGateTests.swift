//
//  MorphCutGateTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("MorphCutGate")
struct MorphCutGateTests {
    @Test func aStillFaceIsMorphed() {
        #expect(MorphCutGate.verdict(faceUnexplained: 0.01, pictureUnexplained: 0.04, move: 0.05, turn: 0.02).0 == .morph)
    }

    @Test func whatTheFlowCantExplainStaysACut() {
        #expect(MorphCutGate.verdict(faceUnexplained: 0.15, pictureUnexplained: 0.04, move: 0.05, turn: 0) == (.plainCut, "face unexplained"))
        #expect(MorphCutGate.verdict(faceUnexplained: 0.01, pictureUnexplained: 0.4, move: 0.05, turn: 0) == (.plainCut, "picture unexplained"))
    }

    @Test func aFaceThatMovedOrTurnedStaysACut() {
        #expect(MorphCutGate.verdict(faceUnexplained: 0.01, pictureUnexplained: 0.04, move: 0.5, turn: 0) == (.plainCut, "face moved"))
        #expect(MorphCutGate.verdict(faceUnexplained: 0.01, pictureUnexplained: 0.04, move: 0.05, turn: 0.4) == (.plainCut, "head turned"))
    }
}
