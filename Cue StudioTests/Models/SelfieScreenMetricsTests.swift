//
//  SelfieScreenMetricsTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

/// How the camera's image lies on the screen: read from the image itself, never from the angle that turns it.
@Suite("SelfieScreenMetrics")
struct SelfieScreenMetricsTests {
    /// iPhone 18 Pro, whose front camera is mounted upright: the recorder took its 0° for an iPad in landscape, laid the picture out 16:9 and
    /// showed it in a small frame in the middle of a black screen (reported 16/12/2026).
    @Test func anUprightImageIsNeverTakenForALandscapeOne() {
        var metrics = SelfieScreenMetrics(screen: CGSize(width: 402, height: 874))
        #expect(!metrics.cameraImageIsLandscape)
        metrics.videoRect = CGRect(x: 0, y: 44, width: 402, height: 715)
        #expect(!metrics.cameraImageIsLandscape)
        // Drawn upright inside a 16:9 space, as the small frame was: it is still upright, so the space is corrected.
        metrics.videoRect = CGRect(x: 137, y: 288, width: 128, height: 227)
        #expect(!metrics.cameraImageIsLandscape)
    }

    @Test func anIPadInLandscapeHasALandscapeImage() {
        var metrics = SelfieScreenMetrics(screen: CGSize(width: 1180, height: 820))
        #expect(metrics.cameraImageIsLandscape)
        metrics.videoRect = CGRect(x: 0, y: 44, width: 1180, height: 664)
        #expect(metrics.cameraImageIsLandscape)
        // A tall window on a screen in landscape (Split View): the image is still across.
        metrics.screen = CGSize(width: 500, height: 820)
        metrics.videoRect = CGRect(x: 0, y: 236, width: 500, height: 281)
        #expect(metrics.cameraImageIsLandscape)
    }

    /// Not drawn yet, or a rect with no size: the screen's shape.
    @Test func beforeTheImageIsDrawnTheScreenSaysIt() {
        var metrics = SelfieScreenMetrics(screen: CGSize(width: 402, height: 874))
        metrics.videoRect = .zero
        #expect(!metrics.cameraImageIsLandscape)
        metrics.screen = CGSize(width: 874, height: 402)
        #expect(metrics.cameraImageIsLandscape)
    }
}
