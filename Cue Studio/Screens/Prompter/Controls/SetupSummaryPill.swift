//
//  SetupSummaryPill.swift
//  Cue Studio
//

import SwiftUI

/// The second half of the toolbar's HUD line: the quality and frame the take records in
/// ("4K · 9:16 ›"), so the creator can check the setup before tapping record. When the values come
/// from a platform recommendation or were changed for this take, it says so first, in yellow
/// ("TIKTOK SETUP · 1080P · 9:16 ›"). Opens "This take". Where the line has no room for the source's name ("CONFIGURACIÓN DE
/// INSTAGRAM"), the HUD asks for it without (`showsSource`), and the values take the source's yellow instead: never a cut word (owner,
/// 02/11/2026).
struct SetupSummaryPill: View {
    /// "4K · 9:16"
    let summary: String
    let source: SetupSource
    let isEnabled: Bool
    var showsSource = true
    let action: () -> Void
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if showsSource, source != .creatorSetup {
                    Text(source.label)
                        .foregroundStyle(Palette.accText)
                    Text("·")
                        .foregroundStyle(Palette.ink3)
                }
                // Without room for the source's name, its yellow says the setup isn't the creator's own; with Differentiate Without
                // Color on, a symbol says it too.
                if differentiateWithoutColor, !showsSource, source != .creatorSetup {
                    Image(systemName: source == .thisTake ? "slider.horizontal.3" : "sparkles")
                        .foregroundStyle(Palette.accText)
                        .accessibilityHidden(true)
                }
                Text(summary)
                    .foregroundStyle(showsSource || source == .creatorSetup ? Palette.ink : Palette.accText)
                // The angle points the layout's way: « ‹ » in Arabic.
                Text(BidiText.reading("›", rightToLeft: layoutDirection == .rightToLeft))
                    .foregroundStyle(Palette.ink2)
            }
            .hudFont()
            .textCase(.uppercase)
            .tracking(0.6)
            .lineLimit(1)
            .fixedSize()
            .frame(minHeight: Metrics.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(Text("Recording setup"))
        .accessibilityValue(Text(source == .creatorSetup ? summary : "\(source.label), \(summary)"))
        .accessibilityHint(Text("Shows what this take records with and where it comes from"))
        .accessibilityIdentifier("prompter.setupButton")
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 4) {
        SetupSummaryPill(summary: "4K · 9:16", source: .creatorSetup, isEnabled: true) {}
        SetupSummaryPill(summary: "1080p · 9:16", source: .recommended(.tiktok), isEnabled: true) {}
        SetupSummaryPill(summary: "4K · 1:1", source: .thisTake, isEnabled: true) {}
    }
    .padding()
    .background(Palette.bg)
}
#endif
