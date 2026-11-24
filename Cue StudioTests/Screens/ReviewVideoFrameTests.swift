//
//  ReviewVideoFrameTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

/// The take's size in its review: a 9:16 take fills an iPhone and fits an iPad, upright or in landscape.
@Suite("ReviewVideoFrame")
struct ReviewVideoFrameTests {
    private let iPhone17 = CGSize(width: 402, height: 874)
    private let iPad13 = CGSize(width: 1032, height: 1376)
    private let iPad13Landscape = CGSize(width: 1376, height: 1032)

    @Test func aPortraitTakeFillsAnIPhone() {
        #expect(ReviewVideoFrame.size(for: .portrait, in: iPhone17) == iPhone17)
    }

    @Test func aPortraitTakeFitsAnIPadWholeWithBlackBesideIt() {
        #expect(ReviewVideoFrame.size(for: .portrait, in: iPad13) == CGSize(width: 774, height: 1376))
        #expect(ReviewVideoFrame.size(for: .portrait, in: iPad13Landscape) == CGSize(width: 581, height: 1032))
    }

    @Test func otherFramesShowAtTheirCropAndNeverTallerThanTheScreen() {
        #expect(ReviewVideoFrame.size(for: .square, in: iPhone17) == CGSize(width: 402, height: 402))
        #expect(ReviewVideoFrame.size(for: .vertical, in: iPhone17) == CGSize(width: 402, height: 502.5))
        #expect(ReviewVideoFrame.size(for: .square, in: iPad13Landscape) == CGSize(width: 1032, height: 1032))
        let wide = ReviewVideoFrame.size(for: .vertical, in: iPad13Landscape)
        #expect(wide.height == 1032 && wide.width < iPad13Landscape.width)
    }

    @Test func anEmptyContainerStaysEmpty() {
        #expect(ReviewVideoFrame.size(for: .portrait, in: .zero) == .zero)
    }
}
