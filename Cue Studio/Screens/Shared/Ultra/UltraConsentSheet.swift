//
//  UltraConsentSheet.swift
//  Cue Studio
//

import SwiftUI

/// Asked before Ultra sends anything: an invitation that is also the permission App Review asks for (5.1.1(i), 5.1.2(i): what goes, to
/// whom, and the creator's yes before anything leaves; owner, 09/12/2026). Ultra AI's ✦ igniting in a band of its galaxy
/// (`UltraConsentHero`), "Meet Ultra AI" with a light that crosses it once, the scripts it may write, three glass rows on what it does that come
/// in one after the other as their symbols light, and the card of what it sends (`UltraConsentCard`): Anthropic named, what never goes, the
/// whole detail behind "See everything sent" and the privacy policy. Up to the largest non-accessibility text size the summary is
/// above the buttons without scrolling: on a small iPhone or with large text the card comes right after the title (`UltraConsentLayout`).
/// Allow and Not now stay at the bottom, and under them, where Apple Intelligence writes on this device, that it still drafts without Ultra
/// AI. Allowing it is separate from the Apple Intelligence switch, saying no changes nothing else in Cue, and nothing leaves the device before
/// Allow.
struct UltraConsentSheet: View {
    /// Allowing it writes the script at once (Find inspiration's idea), and the button says so; elsewhere it only picks Ultra AI.
    var writesNow = false
    /// The permission is given by the caller (`UltraConsentService.grant`), which then goes on.
    let onAllow: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(UltraScriptService.self) private var ultra
    @Environment(AIStatus.self) private var aiStatus
    /// The page has come in (the title's light, the rows, the button's shine follow it).
    @State private var opened = false
    @State private var showsDetails = false
    @State private var measures = UltraConsentLayout.Measures(top: Self.top, hero: UltraConsentHero.compactHeight, spacing: Self.spacing)

    /// When the title's light crosses it and when the first row comes in, after the ✦ ignites (`UltraConsentHero.ignition`).
    private static let titleLight = 0.85
    private static let rowsFrom = 1.0
    /// Clear of the sheet's grabber.
    private static let top: CGFloat = 18
    private static let spacing: CGFloat = 14

    private var layout: UltraConsentLayout {
        UltraConsentLayout.choose(measures, compactWidth: widthClass != .regular, accessibilitySize: typeSize.isAccessibilitySize)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    page
                        .padding(EdgeInsets(top: Self.top, leading: Metrics.gutter, bottom: 16, trailing: Metrics.gutter))
                        // An iPad's page-sized sheet keeps the page in its middle; an iPhone's starts at the top, so opening the details grows
                        // the card downwards.
                        .frame(minHeight: measures.visible, alignment: widthClass == .regular ? .center : .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                // What scrolls under the buttons fades instead of being cut.
                .scrollEdgeEffectStyle(.soft, for: .bottom)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measures.visible = $0 }
                .task(id: showsDetails) {
                    guard showsDetails else { return }
                    // Once the card has grown (there is nothing to scroll before it has), its top goes to the top, so what opened is in view.
                    try? await Task.sleep(for: .milliseconds(80))
                    withAnimation(CueMotion.animation(CueMotion.card, reduced: reduceMotion)) { proxy.scrollTo(Self.cardID, anchor: .top) }
                }
            }
            footer
        }
        .onAppear { opened = true }
        .presentationDetents([.large])
        // A page, not a form, where there is room (iPad): the form's 640 pt kept the card under the fold. Compact width (iPhone) is the same
        // full-height sheet either way. Opened from Find inspiration's sheet it stays that sheet's size (iPadOS keeps a sheet from a sheet
        // within it), and the card follows the title there when it would not show.
        .presentationSizing(.page)
        .presentationDragIndicator(.visible)
        .cueSheetSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ultra.consent")
    }

    private static let cardID = "ultra.consent.card"

    private var page: some View {
        VStack(spacing: Self.spacing) {
            if layout.showsHero { UltraConsentHero(height: UltraConsentHero.compactHeight) }
            header
            if layout.order == .summaryFirst { card }
            benefits
            if layout.order == .benefitsFirst { card }
        }
    }

    private var card: some View {
        UltraConsentCard(showsDetails: $showsDetails) { measures.summary = $0 }
            // Where opening the details scrolls to: a little above the card, clear of the grabber.
            .background(alignment: .top) {
                Color.clear.frame(height: 1).offset(y: -Self.top).id(Self.cardID).accessibilityHidden(true)
            }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Meet Ultra AI")
                .cueFont(.title, weight: .bold)
                .foregroundStyle(Palette.ink)
                .overlay { titleLight }
                .accessibilityAddTraits(.isHeader)
            // The scripts it may write: the free ones to try it, or this month's with Cue Pro.
            if let allowance = ultra.allowance?.allowance {
                Text(verbatim: UltraAllowanceLabels.consent(allowance))
                    .cueFont(.title3, weight: .semibold)
                    .foregroundStyle(Palette.aiText)
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityIdentifier("ultra.consent.allowance")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measures.header = $0 }
    }

    /// A light that crosses the title once, after the ✦ ignites: a band of the star's cream, kept to the letters.
    private var titleLight: some View {
        GeometryReader { proxy in
            LinearGradient(
                colors: [Palette.Universe.starCream.opacity(0), Palette.Universe.starCream.opacity(0.95), Palette.Universe.starCream.opacity(0)],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: proxy.size.width * 0.35)
            .offset(x: opened && !reduceMotion ? proxy.size.width * 1.1 : -proxy.size.width * 0.45)
            .animation(.easeInOut(duration: 0.9).delay(Self.titleLight), value: opened)
        }
        .mask { Text("Meet Ultra AI").cueFont(.title, weight: .bold) }
        .opacity(reduceMotion ? 0 : 1)
        .allowsHitTesting(false)
    }

    private var benefits: some View {
        VStack(spacing: 6) {
            benefit("Goes further with every idea", systemImage: "sparkles", order: 0)
            benefit("Checks its claims as it writes", systemImage: "checkmark.seal", order: 1)
            benefit("Polished in your voice", systemImage: "waveform", order: 2)
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measures.benefits = $0 }
    }

    /// A glass row: the symbol in a violet disc, lit (bigger, glowing) as the row comes in, and the line; the rows come in one after the
    /// other out of a blur.
    private func benefit(_ title: LocalizedStringKey, systemImage: String, order: Int) -> some View {
        let shown = opened || reduceMotion
        let delay = Self.rowsFrom + 0.12 * Double(order)
        return HStack(spacing: 14) {
            Image(systemName: systemImage)
                .cueFont(.subheadline, weight: .semibold)
                .foregroundStyle(Palette.aiTextStrong)
                .frame(width: 34, height: 34)
                .background { Circle().fill(Palette.aiFill) }
                .overlay { Circle().strokeBorder(Palette.aiBorder, lineWidth: 0.75) }
                .shadow(color: Palette.aiText.opacity(shown ? 0.45 : 0), radius: 8)
                .scaleEffect(shown ? 1 : 0.6)
                .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.58).delay(delay + 0.1), value: opened)
                .accessibilityHidden(true)
            Text(title)
                .cueFont(.callout, weight: .medium)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minHeight: Metrics.hitTarget)
        .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.fill) }
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.glassBorder, lineWidth: 0.75) }
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 12)
        .blur(radius: shown ? 0 : 4)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5).delay(delay), value: opened)
    }

    /// Allow, Not now and, where Apple Intelligence writes here, that saying no keeps it.
    private var footer: some View {
        VStack(spacing: 10) {
            Button {
                onAllow()
                dismiss()
            } label: { Text(allowTitle) }
                .buttonStyle(.cuePrimary(.large))
                .shineSweep(interval: 5)
                .accessibilityIdentifier("ultra.consent.allow")
            Button { dismiss() } label: { Text("Not now") }
                .buttonStyle(.cueSecondary(.large))
                .accessibilityIdentifier("ultra.consent.decline")
                // Esc on a keyboard is "Not now".
                .escapeKey { dismiss() }
            if aiStatus.isAvailable {
                Text("Apple Intelligence still drafts your scripts without it.")
                    .cueFont(.footnote)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ultra.consent.appleNote")
            }
        }
        .padding(EdgeInsets(top: 8, leading: Metrics.gutter, bottom: 12, trailing: Metrics.gutter))
    }

    /// The button says the permission and, while the first scripts are free, that the next one is.
    private var allowTitle: LocalizedStringKey {
        let free = (ultra.allowance?.allowance).map { $0.membership != .paid && $0.freeLeft > 0 } ?? false
        switch (free, writesNow) {
        case (true, true): return "Allow and write it free"
        case (true, false): return "Allow and try free"
        case (false, true): return "Allow and write with Ultra AI"
        case (false, false): return "Allow Ultra AI"
        }
    }
}

#if DEBUG
#Preview {
    Color.black.cueSheet(isPresented: .constant(true)) {
        UltraConsentSheet(onAllow: {})
    }
    .previewEnvironment()
}
#endif
