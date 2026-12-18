//
//  PartsInCameraTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The parts' strip and numbers in the camera (`PartsInCamera`): the stretches takes really read, a dashed rest, parts in the script's order.
@Suite("PartsInCamera")
struct PartsInCameraTests {
    @Test func theStripShowsPartsAsRecordedAndADashedRest() {
        let parts = PartsInCamera(spans: [0..<40, 41..<90], wordCount: 160, isWhole: false)
        #expect(parts.segments.map(\.isRecorded) == [true, true, false], "a word between two parts is where one went on from the other")
        #expect(parts.segments.map(\.words).reduce(0, +) == 160 && parts.partCount == 2)
        #expect(parts.share(of: parts.segments[2]) == 70.0 / 160)
    }

    @Test func aGapInTheMiddleIsDashedInItsPlace() {
        let parts = PartsInCamera(spans: [100..<160, 0..<40], wordCount: 160, isWhole: false)
        #expect(parts.segments.map(\.isRecorded) == [true, false, true])
        #expect(parts.part(startingAt: 40) == .init(number: 2, isAgain: false), "filling the gap makes it part 2: the parts after it are numbered again")
    }

    @Test func aTakeFromAPartsStartRecordsItAgain() {
        let parts = PartsInCamera(spans: [0..<40, 40..<90], wordCount: 160, isWhole: false)
        #expect(parts.part(startingAt: 41) == .init(number: 2, isAgain: true))
        #expect(parts.part(startingAt: 90) == .init(number: 3, isAgain: false))
        #expect(parts.part(startingAt: 0) == .init(number: 1, isAgain: true))
    }
}
