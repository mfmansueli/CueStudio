//
//  LumaPlaneTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("LumaPlane")
struct LumaPlaneTests {
    private func checkerboard(_ size: Int, shift: Int = 0) -> LumaPlane {
        LumaPlane(width: size, height: size, values: (0..<(size * size)).map { index in
            ((index % size + shift) / 4 + (index / size) / 4) % 2 == 0 ? 0.2 : 0.8
        })
    }

    @Test func theSamePictureIsFullyAlike() {
        let plane = checkerboard(32)
        #expect(abs(plane.ssim(plane) - 1) < 1e-9)
        #expect(plane.difference(plane) == 0)
    }

    @Test func aMovedPictureIsLessAlike() {
        #expect(checkerboard(32).ssim(checkerboard(32, shift: 4)) < 0.5)
    }

    @Test func aBlendIsLessSharpThanItsSources() {
        let blend = checkerboard(32).blended(with: checkerboard(32, shift: 4))
        #expect(blend.sharpness < checkerboard(32).sharpness)
    }
}
