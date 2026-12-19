//
//  TakeSwipeTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

@Suite("TakeSwipe")
struct TakeSwipeTests {
    @Test func aClearHorizontalSwipeGoesToTheNeighbor() {
        #expect(TakeSwipe.neighbor(after: CGSize(width: -90, height: 20)) == 1, "left: the next take")
        #expect(TakeSwipe.neighbor(after: CGSize(width: 90, height: -20)) == -1, "right: the one before")
    }

    @Test func aShortOrSlantedDragIsNotASwipe() {
        #expect(TakeSwipe.neighbor(after: CGSize(width: -60, height: 0)) == nil)
        #expect(TakeSwipe.neighbor(after: CGSize(width: 90, height: 70)) == nil)
        #expect(TakeSwipe.neighbor(after: CGSize(width: 0, height: 200)) == nil)
    }
}
