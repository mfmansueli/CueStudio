//
//  CaptureWatermarkTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The free plan's capture mark keeps "CUE STUDIO" on one line on a narrow surface: on an iPhone 15 Pro (15/12/2026) a narrow
/// preview showed "CUE" over "STUDIO".
@MainActor
@Suite("CaptureWatermark")
struct CaptureWatermarkTests {
    private func height(within width: CGFloat) -> CGFloat {
        UIHostingController(rootView: CaptureWatermark.mark).sizeThatFits(in: CGSize(width: width, height: .infinity)).height
    }

    @Test func aNarrowSurfaceShrinksTheNameInsteadOfBreakingIt() {
        #expect(height(within: 70) <= height(within: 1000) + 0.5)
    }
}
