//
//  MonetizationCheckTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

@Suite("MonetizationCheck")
struct MonetizationCheckTests {
    private let tikTok = TestData.preset(.tiktok)
    private let reels = TestData.preset(.reels)

    @Test func countsDownToTheMinimum() {
        #expect(MonetizationCheck.secondsMissing(elapsed: 42, preset: tikTok) == 18)
        #expect(MonetizationCheck.chipLabel(elapsed: 42, preset: tikTok) == "18s to 1:00")
        #expect(MonetizationCheck.warningTitle(elapsed: 42, preset: tikTok) == "18s short of 1:00")
    }

    @Test func pastTheMinimumIsMonetizable() {
        #expect(MonetizationCheck.secondsMissing(elapsed: 61, preset: tikTok) == nil)
        #expect(MonetizationCheck.chipLabel(elapsed: 61, preset: tikTok) == "Length goal met · 1:00", "The length, never a promise of earnings")
        #expect(MonetizationCheck.warningTitle(elapsed: 61, preset: tikTok) == nil)
    }

    /// Decision I (18/12/2026): past the network's maximum the chip says so, the whole video counted, every part of it; nothing stops.
    @Test func aVideoPastTheNetworksMaximumIsSaid() {
        var shorts = TestData.preset(.shorts)
        shorts.maximum = 180
        #expect(MonetizationCheck.chipLabel(elapsed: 180, preset: shorts) == nil, "at the maximum it still fits")
        #expect(MonetizationCheck.chipLabel(elapsed: 181, preset: shorts) == "Past the 3:00 maximum")
        #expect(MonetizationCheck.pastMaximum(elapsed: 181, preset: shorts) == 180)
        var tikTok = tikTok
        tikTok.maximum = 600
        #expect(MonetizationCheck.chipLabel(elapsed: 601, preset: tikTok) == "Past the 10:00 maximum", "the maximum says more than the goal met")
        #expect(MonetizationCheck.warningTitle(elapsed: 601, preset: tikTok) == nil)
    }

    @Test func platformsWithoutMinimumNeverWarn() {
        #expect(MonetizationCheck.secondsMissing(elapsed: 5, preset: reels) == nil)
        #expect(MonetizationCheck.chipLabel(elapsed: 5, preset: reels) == nil)
        #expect(MonetizationCheck.secondsMissing(elapsed: 5, preset: nil) == nil)
    }
}
