//
//  UltraConsentLayoutTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

/// Ultra AI's permission sheet keeps the summary of what it sends above Allow without scrolling (`UltraConsentLayout`): the usual order where it
/// fits, the card right after the title where it doesn't, then without the ✦ band; at the accessibility sizes on an iPhone the card follows the
/// title.
@Suite("Ultra AI permission layout")
struct UltraConsentLayoutTests {
    /// iPhone 17 at the default size, as measured on the sheet: everything fits in the usual order.
    private let roomy = UltraConsentLayout.Measures(
        top: 8, hero: 64, header: 62, benefits: 144, summary: 150, spacing: 14, visible: 620
    )

    @Test func theUsualOrderWhereTheSummaryFits() {
        #expect(UltraConsentLayout.choose(roomy, compactWidth: true, accessibilitySize: false) == .usual)
        // 8 + 64 + 14 + 62 + 14 + 144 + 14 + 150 = 470: exactly at the fold still fits.
        var exact = roomy
        exact.visible = 470
        #expect(UltraConsentLayout.choose(exact, compactWidth: true, accessibilitySize: false) == .usual)
    }

    @Test func theCardFollowsTheTitleWhenTheBenefitsWouldPushItUnderTheFold() {
        var small = roomy
        small.visible = 469
        let layout = UltraConsentLayout.choose(small, compactWidth: true, accessibilitySize: false)
        #expect(layout.order == .summaryFirst)
        #expect(layout.showsHero)
    }

    @Test func theBandGoesWhenEvenThatIsNotEnough() {
        var tiny = roomy
        // 8 + 62 + 14 + 64 + 14 + 150 = 312 with the band.
        tiny.visible = 311
        #expect(UltraConsentLayout.choose(tiny, compactWidth: true, accessibilitySize: false) == UltraConsentLayout(order: .summaryFirst, showsHero: false))
    }

    @Test func accessibilitySizesPutTheCardAfterTheTitleOnAnIPhoneOnly() {
        let iPhone = UltraConsentLayout.choose(roomy, compactWidth: true, accessibilitySize: true)
        #expect(iPhone.order == .summaryFirst)
        #expect(UltraConsentLayout.choose(roomy, compactWidth: false, accessibilitySize: true) == .usual)
    }

    @Test func beforeTheFirstMeasureNothingMoves() {
        let unmeasured = UltraConsentLayout.Measures()
        #expect(UltraConsentLayout.choose(unmeasured, compactWidth: true, accessibilitySize: false) == .usual)
        #expect(UltraConsentLayout.choose(unmeasured, compactWidth: true, accessibilitySize: true).order == .summaryFirst)
    }
}
