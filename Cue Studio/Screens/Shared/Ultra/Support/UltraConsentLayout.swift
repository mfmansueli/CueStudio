//
//  UltraConsentLayout.swift
//  Cue Studio
//

import CoreGraphics

/// Where Ultra AI's permission sheet puts what it sends (App Review 5.1.1(i), 5.1.2(i); owner, 09/12/2026): the summary's two sentences
/// are on screen above Allow without scrolling. The usual order is the ✦ galaxy, the title, the three benefits and the summary card, the galaxy
/// as tall as the room left above the fold lets it be (from `band` to `tallest`, drawn in its own shape: owner, 09/12/2026, the 64 pt band
/// squeezed it); when the summary would end under the fold even with the band (a small iPhone, a large text size) the card comes right after
/// the title under the band, and when even that is not enough the band goes. At the accessibility text sizes on an iPhone the card always follows
/// the title (the sheet may scroll there). Every height is measured in its own place, so what it picks never changes what it measured.
nonisolated struct UltraConsentLayout: Equatable, Sendable {
    nonisolated enum Order: Equatable, Sendable {
        /// Title, benefits, then the summary card.
        case benefitsFirst
        /// Title, the summary card, then the benefits.
        case summaryFirst
    }

    /// What the sheet measured, in points.
    nonisolated struct Measures: Equatable, Sendable {
        /// The space above the first piece.
        var top: CGFloat = 0
        /// The title and the scripts it may write.
        var header: CGFloat = 0
        /// The three benefits.
        var benefits: CGFloat = 0
        /// The card from its top edge to the end of the summary's second sentence.
        var summary: CGFloat = 0
        /// The gap between two pieces.
        var spacing: CGFloat = 0
        /// The sheet's height above the fixed buttons.
        var visible: CGFloat = 0
    }

    var order: Order
    /// The ✦ galaxy's height; 0 without it.
    var heroHeight: CGFloat

    var showsHero: Bool { heroHeight > 0 }

    /// The lowest the galaxy goes before it leaves: a band over the title.
    static let band: CGFloat = 64
    /// The tallest it grows to, so the title stays near the top of the sheet.
    static let tallest: CGFloat = 168
    /// Kept between the summary's end and the fold when the galaxy grows, where the sheet's soft edge starts to fade what scrolls.
    static let breathing: CGFloat = 20

    static let usual = UltraConsentLayout(order: .benefitsFirst, heroHeight: band)

    /// - Parameters:
    ///   - compactWidth: an iPhone (or a narrow window); a page-sized sheet on iPad keeps the usual order when it fits.
    ///   - accessibilitySize: one of the accessibility text sizes.
    static func choose(_ measures: Measures, compactWidth: Bool, accessibilitySize: Bool) -> UltraConsentLayout {
        let summaryFirst = UltraConsentLayout(order: .summaryFirst, heroHeight: band)
        // Before the first measure: the usual page, or the card after the title where it always goes.
        guard measures.visible > 0, measures.summary > 0 else { return compactWidth && accessibilitySize ? summaryFirst : .usual }
        // Everything but the galaxy, each piece with the gap after it (the galaxy's own gap included).
        let toCard = measures.top + measures.spacing + measures.header + measures.spacing
        let usualRoom = measures.visible - (toCard + measures.benefits + measures.spacing + measures.summary)
        if !(compactWidth && accessibilitySize), usualRoom >= band {
            return UltraConsentLayout(order: .benefitsFirst, heroHeight: min(tallest, max(band, usualRoom - breathing)))
        }
        if measures.visible - (toCard + measures.summary) >= band { return summaryFirst }
        return UltraConsentLayout(order: .summaryFirst, heroHeight: 0)
    }
}
