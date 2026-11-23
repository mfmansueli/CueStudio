//
//  StoreProductsLoadTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// When the App Store's answer counts as the prices having failed. A load that brought one plan of the two is a failure too: the paywall
/// picks Annual, and with only Monthly loaded it showed "/ year" with no price and a buy button that couldn't be tapped, with no retry, for
/// the whole session (QA 23/11/2026). `StoreManager.loadProducts` asks again, and the paywall offers its retry, while a plan is missing.
@Suite("Store products load")
struct StoreProductsLoadTests {
    @Test func onlyOnePlanLoadedIsAFailureToRetry() {
        #expect(StoreManager.missesAPlan([.monthly]))
        #expect(StoreManager.missesAPlan([.annual]))
    }

    @Test func nothingLoadedIsAFailure() {
        #expect(StoreManager.missesAPlan([]))
    }

    @Test func everyPlanLoadedIsNoFailure() {
        #expect(!StoreManager.missesAPlan(Set(ProPlan.allCases)))
    }
}
