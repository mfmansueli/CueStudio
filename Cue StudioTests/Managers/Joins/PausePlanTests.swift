//
//  PausePlanTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("PausePlan")
struct PausePlanTests {
    @Test func readsTheMarkAfterAWord() {
        #expect(PausePlan.mark(after: "hoje,") == .comma)
        #expect(PausePlan.mark(after: "fim.") == .sentence)
        #expect(PausePlan.mark(after: "sério?") == .sentence)
        #expect(PausePlan.mark(after: "então") == .unmarked)
        #expect(PausePlan.mark(after: "fim.", endsParagraph: true) == .paragraph)
    }

    @Test func longerMarksKeepLongerPauses() {
        let kept = PausePlan.Mark.allCases.map(PausePlan.kept)
        #expect(kept == kept.sorted())
    }
}
