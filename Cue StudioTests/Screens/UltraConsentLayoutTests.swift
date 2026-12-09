//
//  UltraConsentLayoutTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

/// Ultra AI's permission sheet keeps the summary of what it sends above Allow without scrolling (`UltraConsentLayout`): the usual order where it
/// fits, with the ✦ galaxy as tall as the room left lets it be; the card right after the title where it doesn't, then without the galaxy; at the
/// accessibility sizes on an iPhone the card follows the title.
@Suite("Ultra AI permission layout")
struct UltraConsentLayoutTests {
    /// iPhone 17 at the default size, as measured on the sheet: 8 + 14 + 62 + 14 + 144 + 14 + 150 = 406 without the galaxy.
    private let roomy = UltraConsentLayout.Measures(top: 8, header: 62, benefits: 144, summary: 150, spacing: 14, visible: 620)

    @Test func theGalaxyTakesTheRoomLeftAboveTheFoldUpToItsTallest() {
        // 620 − 406 = 214 of room: more than the tallest.
        #expect(UltraConsentLayout.choose(roomy, compactWidth: true, accessibilitySize: false) == UltraConsentLayout(order: .benefitsFirst, heroHeight: 168))
        // 520 − 406 = 114, less the breathing space over the fold.
        var middle = roomy
        middle.visible = 520
        #expect(UltraConsentLayout.choose(middle, compactWidth: true, accessibilitySize: false) == UltraConsentLayout(order: .benefitsFirst, heroHeight: 94))
    }

    @Test func theBandWhereOnlyTheBandFits() {
        // 406 + 64 = 470: exactly at the fold still fits, as a band.
        var exact = roomy
        exact.visible = 470
        #expect(UltraConsentLayout.choose(exact, compactWidth: true, accessibilitySize: false) == .usual)
        exact.visible = 480
        #expect(UltraConsentLayout.choose(exact, compactWidth: true, accessibilitySize: false).heroHeight == UltraConsentLayout.band)
    }

    @Test func theCardFollowsTheTitleWhenTheBenefitsWouldPushItUnderTheFold() {
        var small = roomy
        small.visible = 469
        let layout = UltraConsentLayout.choose(small, compactWidth: true, accessibilitySize: false)
        #expect(layout == UltraConsentLayout(order: .summaryFirst, heroHeight: UltraConsentLayout.band))
    }

    @Test func theBandGoesWhenEvenThatIsNotEnough() {
        var tiny = roomy
        // 8 + 14 + 62 + 14 + 150 = 248, and the band's 64: 312.
        tiny.visible = 311
        let layout = UltraConsentLayout.choose(tiny, compactWidth: true, accessibilitySize: false)
        #expect(layout == UltraConsentLayout(order: .summaryFirst, heroHeight: 0))
        #expect(!layout.showsHero)
    }

    @Test func accessibilitySizesPutTheCardAfterTheTitleOnAnIPhoneOnly() {
        let iPhone = UltraConsentLayout.choose(roomy, compactWidth: true, accessibilitySize: true)
        #expect(iPhone == UltraConsentLayout(order: .summaryFirst, heroHeight: UltraConsentLayout.band))
        #expect(UltraConsentLayout.choose(roomy, compactWidth: false, accessibilitySize: true).order == .benefitsFirst)
    }

    @Test func beforeTheFirstMeasureNothingMoves() {
        let unmeasured = UltraConsentLayout.Measures()
        #expect(UltraConsentLayout.choose(unmeasured, compactWidth: true, accessibilitySize: false) == .usual)
        #expect(UltraConsentLayout.choose(unmeasured, compactWidth: true, accessibilitySize: true).order == .summaryFirst)
    }
}
