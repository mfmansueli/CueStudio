//
//  FrontCameraPlacementTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// Where the front camera sits on each iPad, from its model identifier (Apple's spec pages and everymac's table), and the side of the
/// screen it is beside in each orientation.
@Suite("FrontCameraPlacement")
struct FrontCameraPlacementTests {
    @Test(arguments: [
        "iPad13,18", "iPad13,19", // iPad (10th generation)
        "iPad14,8", "iPad14,9", "iPad14,10", "iPad14,11", // iPad Air (M2)
        "iPad15,3", "iPad15,4", "iPad15,5", "iPad15,6", // iPad Air (M3)
        "iPad15,7", "iPad15,8", // iPad (A16)
        "iPad16,3", "iPad16,4", "iPad16,5", "iPad16,6", // iPad Pro (M4)
        "iPad16,8", "iPad16,9", "iPad16,10", "iPad16,11", // iPad Air (M4)
        "iPad17,1", "iPad17,2", "iPad17,3", "iPad17,4", // iPad Pro (M5)
        "iPad19,1", "iPad19,2", // iPad mini (A20 Pro)
    ])
    func landscapeCameraModelsAreLongEdge(_ model: String) {
        #expect(FrontCameraPlacement.forModel(model) == .longEdge)
    }

    @Test(arguments: [
        "iPad8,9", "iPad11,6", "iPad12,1", // older iPads, Pros, minis
        "iPad13,1", "iPad13,2", "iPad13,16", "iPad13,17", // iPad Air (4th and 5th generation)
        "iPad13,4", "iPad13,8", "iPad13,11", // iPad Pro (M1)
        "iPad14,1", "iPad14,2", // iPad mini (6th generation)
        "iPad14,3", "iPad14,6", // iPad Pro (M2)
        "iPad16,1", "iPad16,2", // iPad mini (A17 Pro)
    ])
    func portraitCameraModelsAreShortEdge(_ model: String) {
        #expect(FrontCameraPlacement.forModel(model) == .shortEdge)
    }

    @Test func iPhonesAndMacsAreShortEdgeAndANewIPadIsLongEdge() {
        #expect(FrontCameraPlacement.forModel("iPhone18,1") == .shortEdge)
        #expect(FrontCameraPlacement.forModel("Mac16,1") == .shortEdge)
        #expect(FrontCameraPlacement.forModel("x86_64") == .shortEdge)
        // Every iPad since 2024 moved the camera to the long edge: one not in the table yet is taken as one of them.
        #expect(FrontCameraPlacement.forModel("iPad21,1") == .longEdge)
    }

    /// The camera is right of the screen held upright with the connector at the bottom (Apple: "Front, to the right of display").
    @Test func theLensIsBesideTheScreenOnlyUpright() {
        let long = FrontCameraPlacement.longEdge
        #expect(long.side(in: .portrait) == .right)
        #expect(long.side(in: .portraitUpsideDown) == .left)
        #expect(long.side(in: .landscapeLeft) == nil)
        #expect(long.side(in: .landscapeRight) == nil)
        for orientation in [FrontCameraPlacement.Orientation.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight] {
            #expect(FrontCameraPlacement.shortEdge.side(in: orientation) == nil)
        }
    }
}
