//
//  ColorMatchTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("ColorMatch")
struct ColorMatchTests {
    /// Sharma, Wu and Dalal's CIEDE2000 test data, pairs 1 and 7.
    @Test func deltaEMatchesThePublishedPairs() {
        let first = ColorMatch.deltaE(ColorMatch.Lab(l: 50, a: 2.6772, b: -79.7751), ColorMatch.Lab(l: 50, a: 0, b: -82.7485))
        #expect(abs(first - 2.0425) < 0.001)
        let seventh = ColorMatch.deltaE(ColorMatch.Lab(l: 50, a: 0, b: 0), ColorMatch.Lab(l: 50, a: -1, b: 2))
        #expect(abs(seventh - 2.3669) < 0.001)
    }

    @Test func gainsUndoAWhiteBalanceShift() {
        let truth = [ColorMatch.RGB(r: 0.4, g: 0.3, b: 0.25), ColorMatch.RGB(r: 0.2, g: 0.22, b: 0.3)]
        let shifted = truth.map { ColorMatch.RGB(r: $0.r * 1.2, g: $0.g, b: $0.b * 0.85) }
        let gains = ColorMatch.gains(from: shifted, to: truth)
        #expect(ColorMatch.deltaE(ColorMatch.applying(gains, to: shifted[0]), truth[0]) < 0.01)
    }

    @Test func gainsStayInsideTheirRange() {
        let gains = ColorMatch.gains(from: [ColorMatch.RGB(r: 0.1, g: 0.1, b: 0.1)], to: [ColorMatch.RGB(r: 0.9, g: 0.1, b: 0.01)])
        #expect(gains.r == ColorMatch.gainRange.upperBound)
        #expect(gains.b == ColorMatch.gainRange.lowerBound)
    }
}
