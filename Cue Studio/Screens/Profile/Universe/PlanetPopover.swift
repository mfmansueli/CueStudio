//
//  PlanetPopover.swift
//  Cue Studio
//

import SwiftUI

/// What a tap on a planet says (9.2): "● TikTok", "12 VIDEOS IN 2026", "40 more to unlock brighter glow" (the live year only) and **See in Takes ›**.
struct PlanetPopover: View {
    let platform: Platform
    let count: Int
    let year: Int
    let isLive: Bool
    let onSeeInTakes: () -> Void

    /// VoiceOver goes to the card as it opens, so what the planet says is read without a search.
    @AccessibilityFocusState private var infoIsFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Read as one: the planet, its count and what comes next.
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Circle().fill(platform.tint).frame(width: 7, height: 7)
                    Text(platform.label).cueFont(17, weight: .semibold).foregroundStyle(Palette.ink)
                }
                Text("\(count) VIDEOS IN \(String(year))")
                    .monoFont(size: 11, weight: .semibold).interfaceTracking(1).foregroundStyle(Palette.accText)
                if isLive, let next = PlanetSize.next(videos: count) {
                    Text("\(next.remaining) more to unlock \(PlanetPopover.detailName(next.detail))")
                        .cueFont(12.5).foregroundStyle(Palette.ink2)
                        // On two lines when one is too short ("Nog 2 om een helderdere gloed te ontgrendelen"): never cut (owner, 02/11/2026).
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityFocused($infoIsFocused)
            Button(action: onSeeInTakes) {
                Text("See in Takes ›").cueFont(14, weight: .semibold).foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity).frame(minHeight: 32)
                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 5)
            .accessibilityIdentifier("universe.planetSeeInTakes")
        }
        .onAppear { infoIsFocused = true }
        .padding(14)
        .background(Palette.Universe.popover, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.glassBorder.opacity(0.8), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.45), radius: 20, y: 8)
        .accessibilityElement(children: .contain)
    }

    /// What the next detail is called in "N more to unlock …".
    static func detailName(_ detail: PlanetSize.Detail) -> String {
        switch detail {
        case .sphere, .glow: String(localized: "brighter glow")
        case .ring: String(localized: "a thin ring")
        case .moon: String(localized: "a small moon")
        }
    }
}
