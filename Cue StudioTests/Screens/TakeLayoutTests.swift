//
//  TakeLayoutTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// Takes opens as a list until the creator picks (owner, 19/12/2026); a pick from any version stays.
@Suite("TakeLayout")
struct TakeLayoutTests {
    @Test func takesIsAListUntilTheCreatorPicks() {
        #expect(TakeLayout(kept: nil) == .list)
    }

    @Test(arguments: TakeLayout.allCases)
    func aPickStays(layout: TakeLayout) {
        #expect(TakeLayout(kept: layout.rawValue) == layout)
    }

    @Test func aLayoutThisVersionCantReadIsTheList() {
        #expect(TakeLayout(kept: "carousel") == .list)
    }
}
