//
//  UltraConsentCard.swift
//  Cue Studio
//

import SwiftUI

/// What Ultra AI sends, on its permission sheet (App Review 5.1.1(i), 5.1.2(i); owner, 09/12/2026): a violet glass card with what goes and to
/// whom (Anthropic, in bold), what never goes and what Anthropic does with it, then "See everything sent", which opens the whole detail in the
/// card (`UltraConsentDetails`), and the privacy policy's link. The summary's height is reported so the sheet can keep it above Allow
/// (`UltraConsentLayout`).
struct UltraConsentCard: View {
    @Binding var showsDetails: Bool
    /// The card's height from its top edge to the end of the summary's second sentence.
    var onSummaryHeight: (CGFloat) -> Void = { _ in }

    static let inset: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onSummaryHeight($0 + Self.inset) }
            Rectangle()
                .fill(Palette.glassBorder)
                .frame(height: 1)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            DisclosureGroup(isExpanded: $showsDetails) {
                UltraConsentDetails()
            } label: {
                Text(showsDetails ? "Hide details" : "See everything sent")
                    .cueFont(.subheadline, weight: .semibold)
            }
            .disclosureGroupStyle(UltraDetailsDisclosureStyle(accessory: policyLink, identifier: "ultra.consent.detailsToggle"))
        }
        .padding(EdgeInsets(top: Self.inset, leading: Self.inset, bottom: 4, trailing: Self.inset))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.aiFill) }
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.aiBorder, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ultra.consent.card")
    }

    /// The title and the two sentences every creator sees before Allow.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.up.right")
                    .cueFont(.footnote, weight: .bold)
                    .foregroundStyle(Palette.aiTextStrong)
                    .frame(width: 28, height: 28)
                    .background { Circle().fill(Palette.aiFill) }
                    .overlay { Circle().strokeBorder(Palette.aiBorder, lineWidth: 0.75) }
                    .accessibilityHidden(true)
                Text("What Ultra AI sends")
                    .cueFont(.callout, weight: .semibold)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(sentTo)
                .cueFont(.subheadline)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityIdentifier("ultra.consent.disclosure")
            Text("Never your name, videos, photos or other scripts. Anthropic doesn’t train on it and deletes it within 30 days.")
                .cueFont(14)
                .foregroundStyle(Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .accessibilityIdentifier("ultra.consent.neverSent")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Who receives it, the company's name brighter than the sentence. In the interface language picked in Cue, which
    /// `AttributedString(localized:)` on its own doesn't follow (`String+InterfaceLanguage`).
    private var sentTo: AttributedString {
        var resource = LocalizedStringResource(
            "Your idea, your choices and your My Cue Voice preferences go to **Anthropic**, the company whose AI model writes the script."
        )
        if let locale = InterfaceLocale.current {
            resource.locale = locale
        }
        var text = AttributedString(localized: resource)
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].foregroundColor = Palette.ink
        }
        return text
    }

    /// Cue's privacy policy, as Settings opens it.
    @ViewBuilder private var policyLink: some View {
        if let url = AppLinks.privacyPolicy {
            Link(destination: url) {
                Text("Privacy policy")
                    .cueFont(.subheadline, weight: .semibold)
                    .foregroundStyle(Palette.aiText)
                    .frame(minHeight: Metrics.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("ultra.consent.privacyPolicy")
        }
    }
}
