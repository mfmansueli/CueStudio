//
//  JoinChecksTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The order an export's cuts are decided in (`JoinChecks`): the longest pause heard first.
@Suite("JoinChecks")
struct JoinChecksTests {
    /// The first test of every stage: an edit with no cut has nothing to decide.
    @Test func anEditWithNoCutHasNothing() {
        #expect(JoinChecks.ordered([], in: TakeEdit(sourceDuration: 10, aspect: .portrait)).isEmpty)
    }

    @Test func theLongestPauseComesFirst() {
        let edit = ThreePauses.edit()
        #expect(edit.timeline.segments.count == 4)
        #expect(JoinChecks.ordered([1, 2, 3], in: edit) == [2, 3, 1])
        #expect(abs(JoinChecks.pauseLength(atJoin: 2, in: edit) - 2.5) < 0.000_1)
        #expect(JoinChecks.pauseLength(atJoin: 0, in: edit) == 0)
    }
}
