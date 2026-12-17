//
//  CutFramePickerTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

@Suite("CutFramePicker")
struct CutFramePickerTests {
    private func face(x: Double, eyes: Double = 0.3) -> JoinFace {
        JoinFace(box: CGRect(x: x, y: 0.5, width: 0.2, height: 0.25), yaw: 0, roll: 0, pitch: 0, leftEye: eyes, rightEye: eyes, mouth: 0)
    }

    @Test func picksTheMostAlikeFaces() throws {
        let ends = [0.30, 0.35, 0.40].enumerated().map { CutFramePicker.Candidate(time: Double($0.offset), face: face(x: $0.element)) }
        let starts = [0.50, 0.42, 0.60].enumerated().map { CutFramePicker.Candidate(time: Double($0.offset), face: face(x: $0.element)) }
        let choice = try #require(CutFramePicker.pick(ends: ends, starts: starts, usualEyes: 0.3))
        #expect(choice.end == 2)
        #expect(choice.start == 1)
    }

    @Test func avoidsABlink() throws {
        let ends = [CutFramePicker.Candidate(time: 0, face: face(x: 0.4, eyes: 0.05)), .init(time: 1, face: face(x: 0.38))]
        let starts = [CutFramePicker.Candidate(time: 0, face: face(x: 0.4))]
        let choice = try #require(CutFramePicker.pick(ends: ends, starts: starts, usualEyes: 0.3))
        #expect(choice.end == 1)
    }

    @Test func noFaceNoChoice() {
        #expect(CutFramePicker.pick(ends: [.init(time: 0, face: nil)], starts: [.init(time: 0, face: nil)], usualEyes: 0.3) == nil)
    }
}
