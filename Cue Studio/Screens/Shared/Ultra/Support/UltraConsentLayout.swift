//
//  UltraConsentLayout.swift
//  Cue Studio
//

import CoreGraphics

/// Where Ultra AI's permission sheet puts what it sends (App Review 5.1.1(i), 5.1.2(i); owner, 09/12/2026): the summary's two sentences
/// are on screen above Allow without scrolling. The usual order is the ✦ band, the title, the three benefits and the summary card; when the
/// summary would end under the fold (a small iPhone, a large text size) the card comes right after the title, and when even that is not enough
/// the decorative band goes. At the accessibility text sizes on an iPhone the card always follows the title (the sheet may scroll there). Every
/// height is measured in its own place, so the order it picks never changes what it measured.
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
        /// The ✦ band.
        var hero: CGFloat = 0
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
    var showsHero: Bool

    static let usual = UltraConsentLayout(order: .benefitsFirst, showsHero: true)

    /// - Parameters:
    ///   - compactWidth: an iPhone (or a narrow window); a page-sized sheet on iPad keeps the usual order when it fits.
    ///   - accessibilitySize: one of the accessibility text sizes.
    static func choose(_ measures: Measures, compactWidth: Bool, accessibilitySize: Bool) -> UltraConsentLayout {
        let summaryFirst = UltraConsentLayout(order: .summaryFirst, showsHero: true)
        // Before the first measure: the usual page, or the card after the title where it always goes.
        guard measures.visible > 0, measures.summary > 0 else { return compactWidth && accessibilitySize ? summaryFirst : .usual }
        let toTitle = measures.top + measures.header + measures.spacing
        let withHero = toTitle + measures.hero + measures.spacing
        if !(compactWidth && accessibilitySize), withHero + measures.benefits + measures.spacing + measures.summary <= measures.visible {
            return .usual
        }
        if withHero + measures.summary <= measures.visible { return summaryFirst }
        return UltraConsentLayout(order: .summaryFirst, showsHero: false)
    }
}
