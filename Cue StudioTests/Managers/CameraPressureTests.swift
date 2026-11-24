//
//  CameraPressureTests.swift
//  Cue StudioTests
//

import AVFoundation
import Testing
@testable import Cue_Studio

/// What the camera does under system pressure: fewer frames a second, never more than asked.
@Suite("CameraPressure")
struct CameraPressureTests {
    @Test func levelsMapToThreeSteps() {
        #expect(CameraPressure(level: .nominal) == .normal)
        #expect(CameraPressure(level: .fair) == .normal)
        #expect(CameraPressure(level: .serious) == .serious)
        #expect(CameraPressure(level: .critical) == .critical)
        #expect(CameraPressure(level: .shutdown) == .critical)
    }

    @Test func theFrameRateStepsDownAndNeverUp() {
        #expect(CameraPressure.normal.frameRate(for: .fps60) == .fps60)
        #expect(CameraPressure.serious.frameRate(for: .fps60) == .fps30)
        #expect(CameraPressure.serious.frameRate(for: .fps24) == .fps24)
        #expect(CameraPressure.critical.frameRate(for: .fps60) == .fps24)
        #expect(CameraPressure.critical.frameRate(for: .fps30) == .fps24)
    }
}
