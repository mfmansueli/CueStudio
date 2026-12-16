//
//  TextPictureDrawerTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// The picture under the fingers of a text with an effect is painted away from the main thread (`TextPictureDrawer`), one
/// at a time with only the newest request waiting, and lands so the text's picture and place agree (`TextManipulation`).
@MainActor
@Suite("Text gestures · picture drawn aside")
struct TextPictureDrawerTests {
    /// A picture whose box width names it.
    private nonisolated static func picture(_ name: CGFloat) -> TextOverlayRenderer.Drawing {
        TextOverlayRenderer.Drawing(image: UIImage(), box: CGSize(width: name, height: 10), bleed: 0)
    }

    /// Each waits by polling (`Wait.until`), not on a continuation under a time limit: with the whole suite running, the main actor can
    /// be busy for a minute, and a test past its limit makes Xcode kill the host with the tests queued in it (22/11/2026).
    @Test func aFastDragDrawsTheFirstAndTheNewestOnly() async {
        let drawer = TextPictureDrawer()
        var landed: [CGFloat] = []
        drawer.draw({ Thread.sleep(forTimeInterval: 0.15); return Self.picture(1) }, then: { landed.append($0?.box.width ?? 0) })
        drawer.draw({ Self.picture(2) }, then: { landed.append($0?.box.width ?? 0) })
        drawer.draw({ Self.picture(3) }, then: { landed.append($0?.box.width ?? 0) })
        await Wait.until(timeout: .seconds(120)) { landed.count == 2 }
        #expect(landed == [1, 3])
    }

    @Test func aPictureWaitingWhenTheGestureEndsNeverLands() async throws {
        let drawer = TextPictureDrawer()
        var landed: [CGFloat] = []
        drawer.draw({ Thread.sleep(forTimeInterval: 0.1); return Self.picture(1) }, then: { landed.append($0?.box.width ?? 0) })
        drawer.draw({ Self.picture(2) }, then: { landed.append($0?.box.width ?? 0) })
        drawer.cancel()
        await Wait.until(timeout: .seconds(120)) { !landed.isEmpty }
        // The one waiting would be drawn right after the first: given the time, it still never lands.
        try await Task.sleep(for: .milliseconds(300))
        #expect(landed == [1])
    }

    @Test func aSideTabHoldsTheOtherSideWhereItWas() {
        var widened = TextManipulation(
            id: UUID(), grip: .trailing, center: CGPoint(x: 100, y: 100), box: CGSize(width: 100, height: 40), rotation: 0,
            shownScale: 1, opacity: 1, lineWidth: 200
        )
        widened.pixels = 1
        widened.drawing = Self.picture(160)
        // 60 points wider: the middle moves 30 to the right, so the left side stays.
        #expect(widened.sideHeldOffset == CGSize(width: 30, height: 0))
        var leading = TextManipulation(
            id: UUID(), grip: .leading, center: CGPoint(x: 100, y: 100), box: CGSize(width: 100, height: 40), rotation: .pi / 2,
            shownScale: 1, opacity: 1, lineWidth: 200
        )
        leading.drawing = Self.picture(160)
        // Turned a quarter: along the text's own line, the other way for the leading tab.
        #expect(abs(leading.sideHeldOffset.width) < 0.001)
        #expect(abs(leading.sideHeldOffset.height + 30) < 0.001)
    }

    @Test func aSharperPictureOnItsWayIsNotAskedForAgain() {
        var pinched = TextManipulation(
            id: UUID(), grip: .corner, center: .zero, box: CGSize(width: 100, height: 40), rotation: 0, shownScale: 1, opacity: 1,
            lineWidth: 200
        )
        pinched.pixels = 3
        pinched.factor = 1.5
        #expect(pinched.needsSharperPicture(displayScale: 3))
        pinched.asked = 4.5
        #expect(!pinched.needsSharperPicture(displayScale: 3))
        // Twice as big again: sharper still.
        pinched.factor = 2.2
        #expect(pinched.needsSharperPicture(displayScale: 3))
    }

    private static let one = TextLines(starts: [0], length: 12)
    private static let two = TextLines(starts: [0, 9], length: 7)
    private static let three = TextLines(starts: [0, 5, 9], length: 4)

    private func picked(lines: TextLines) -> TextManipulation {
        var pinched = TextManipulation(
            id: UUID(), grip: .body, center: .zero, box: CGSize(width: 100, height: 40), rotation: 0, shownScale: 1, opacity: 1,
            lineWidth: 200
        )
        pinched.pixels = 3
        pinched.lines = lines
        pinched.drawing = Self.picture(300)
        return pinched
    }

    @Test func aPictureIsDrawnAgainOnlyWhenTheLinesBreakElsewhere() {
        var pinched = picked(lines: Self.two)
        pinched.factor = 0.8
        var needs = pinched.needsPicture(withLines: Self.two, displayScale: 3)
        #expect(!needs)
        // The same lines in a face that sets small letters wider: scaled, it would jump as it lands.
        needs = pinched.needsPicture(withLines: TextLines(starts: [0, 9], length: 7.2), displayScale: 3)
        #expect(needs)
        // Until it lands, the picture there is only scales, and its box with it.
        pinched.factor = 0.5
        needs = pinched.needsPicture(withLines: Self.one, displayScale: 3)
        #expect(needs)
        #expect(pinched.currentBox == CGSize(width: 50, height: 20))
        pinched.asked = 1.5
        pinched.askedLines = Self.one
        needs = pinched.needsPicture(withLines: Self.one, displayScale: 3)
        #expect(!needs)
        pinched.land(Self.picture(240), pixels: 1.5, lines: Self.one)
        #expect(pinched.asked == nil && pinched.lines == Self.one)
        // Drawn at half the size, 1.5 pixels a point of its own: 80 points wide now, and half that at a quarter.
        #expect(abs(pinched.currentBox.width - 80) < 0.001)
        pinched.factor = 0.25
        #expect(abs(pinched.currentBox.width - 40) < 0.001)
    }

    @Test func aLatePictureNeverTakesThePlaceOfOneWhoseLinesAreRight() {
        var pinched = picked(lines: Self.two)
        pinched.factor = 0.5
        var needs = pinched.needsPicture(withLines: Self.one, displayScale: 3)
        #expect(needs)
        pinched.asked = 1.5
        pinched.askedLines = Self.one
        // The fingers opened again before it landed: the picture there is the right one.
        pinched.factor = 1
        needs = pinched.needsPicture(withLines: Self.two, displayScale: 3)
        #expect(!needs)
        #expect(pinched.asked == nil)
        pinched.land(Self.picture(240), pixels: 1.5, lines: Self.one)
        #expect(pinched.lines == Self.two && pinched.currentBox.width == 100)
        // Neither has the lines wanted now: the newer of the two shows until the right one lands.
        needs = pinched.needsPicture(withLines: Self.three, displayScale: 3)
        #expect(needs)
        pinched.land(Self.picture(240), pixels: 1.5, lines: Self.one)
        #expect(pinched.lines == Self.one)
    }
}
