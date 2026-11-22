//
//  VoiceMeter.swift
//  Cue Studio
//

import SwiftUI

/// "WHAT CUE KNOWS" with the number at the other end ("88%"), and a bar: how much of the creator Cue knows (9.1 and 9.3), never how good a
/// script is (the owner's item 3, 02/11/2026). One line, the number said once (the owner, 22/11/2026: the level words beside it repeated it).
/// The number is the computed `voiceStrength`, so it moves with every answer, and it counts what reaches the model: both Apple Intelligence
/// routes get all of it. On the My Cue Voice page the bar is the spaceship's fuel tank (`.tank`, `VoiceFuelTank`).
struct VoiceMeter: View {
    enum Style { case bar, tank }

    let strength: Int
    var style: Style = .bar

    /// The meter's name, as VoiceOver reads it and, in capitals, over the bar.
    static var title: String { String(localized: "What Cue knows") }

    /// The number at the end of the line, written the way the language writes a percentage ("72%", "72 %", "%72").
    static func percent(_ strength: Int, locale: Locale) -> String {
        (Double(min(100, max(0, strength))) / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // At the accessibility text sizes the number goes under the name: beside it, both broke into syllables.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    titleLabel
                    percentLabel
                }
            } else {
                HStack {
                    titleLabel
                    Spacer(minLength: 8)
                    percentLabel
                }
            }
            switch style {
            case .bar: bar
            case .tank: VoiceFuelTank(strength: strength).padding(.top, 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Self.title))
        .accessibilityValue(Text(verbatim: Self.percent(strength, locale: locale)))
        .accessibilityIdentifier("voice.meter")
    }

    private var bar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.Slider.track)
                Capsule().fill(Palette.acc).frame(width: proxy.size.width * CGFloat(min(100, max(0, strength))) / 100)
            }
        }
        .frame(height: 4)
    }

    private var titleLabel: some View {
        Text(Self.title)
            .monoFont(size: 10.5, weight: .semibold)
            .textCase(.uppercase)
            .interfaceTracking(1)
            .foregroundStyle(Palette.ink2)
    }

    private var percentLabel: some View {
        Text(verbatim: Self.percent(strength, locale: locale))
            .monoFont(size: 10.5, weight: .semibold)
            .interfaceTracking(1)
            .foregroundStyle(Palette.ink)
            .contentTransition(.numericText(value: Double(strength)))
    }
}

#if DEBUG
#Preview {
    VoiceMeter(strength: 65)
        .padding()
        .background(Palette.surface)
}
#endif
