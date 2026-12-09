//
//  UltraDetailsDisclosureStyle.swift
//  Cue Studio
//

import SwiftUI

/// The disclosure inside Ultra AI's permission card (`UltraConsentCard`): the label with a chevron that turns, as a button of the card's
/// violet, and `accessory` (the privacy policy's link) at the other end of the same line, or under it when the two don't fit side by side
/// (a long language, a large text size). Opened, the content follows in the card, which grows (the sheet scrolls, never a box inside it), on
/// the cards' spring; under Reduce Motion it fades. VoiceOver hears the label and whether it is expanded.
struct UltraDetailsDisclosureStyle<Accessory: View>: DisclosureGroupStyle {
    let accessory: Accessory
    /// The toggle's accessibility identifier (on the button VoiceOver and the UI tests reach).
    var identifier: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    toggle(configuration)
                    Spacer(minLength: 0)
                    accessory
                }
                VStack(alignment: .leading, spacing: 0) {
                    toggle(configuration)
                    accessory
                }
            }
            if configuration.isExpanded {
                configuration.content
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -8)))
            }
        }
    }

    private func toggle(_ configuration: Configuration) -> some View {
        Button {
            withAnimation(CueMotion.animation(CueMotion.card, reduced: reduceMotion)) {
                configuration.isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                configuration.label
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down")
                    .cueFont(.footnote, weight: .bold)
                    .rotationEffect(.degrees(configuration.isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Palette.aiText)
            .frame(minHeight: Metrics.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isExpanded ? Text("Expanded") : Text("Collapsed"))
        .accessibilityIdentifier(identifier)
    }
}
