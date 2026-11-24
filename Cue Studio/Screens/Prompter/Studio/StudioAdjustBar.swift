//
//  StudioAdjustBar.swift
//  Cue Studio
//

import SwiftUI

/// The quick adjustments of Studio's bar: **Size · Line · Margin · Mirror · Remote · Aa**, as the system's glass buttons. Tapping Size, Line or
/// Margin chooses it (one at a time; tapping again lets it go) and its slider (`StudioAdjustSlider`) takes the place of the speed slider under the
/// row, so the bar stays the same size while the creator sets how the text sits for their eyes.
/// Mirror flips the text for a beam-splitter glass, Remote opens Remote Control (its icon is yellow while a controller is connected) and Aa
/// opens Display for the font, colors and background.
///
/// No chip's name is ever cut, in any language (owner, 02/11/2026: "Tam…", "Mar…", "Esp…", "Cont…" in Portuguese): the names use the
/// width the glass button keeps for its own padding, shrink a little at most, and when one still doesn't fit the chips go on two rows
/// (`BalancedRowsLayout`). Remote has a short name of its own here ("Remoto", where Settings says "Controle remoto").
struct StudioAdjustBar: View {
    /// The adjustment chosen, if any; the panel that holds the bar shows its slider.
    @Binding var selected: StudioAdjustment?
    /// How far the sheet that holds the bar is out (`SheetReveal`): the chips arrive one after another as it goes from 0 to 1.
    var progress: CGFloat = 1
    let onMore: () -> Void
    let onRemote: () -> Void
    let isRemoteConnected: Bool
    /// What Remote Control is doing, for VoiceOver ("Not connected", "Connected"…).
    let remoteStatus: String

    @Environment(SessionSetupService.self) private var session
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        BalancedRowsLayout(spacing: 8, minimumScale: Self.minimumScale) {
            ForEach(Array(StudioAdjustment.allCases.enumerated()), id: \.offset) { index, adjustment in
                chip(adjustment).sheetReveal(progress, from: start(of: index), to: end(of: index))
            }
            let first = StudioAdjustment.allCases.count
            mirrorChip.sheetReveal(progress, from: start(of: first), to: end(of: first))
            remoteChip.sheetReveal(progress, from: start(of: first + 1), to: end(of: first + 1))
            moreChip.sheetReveal(progress, from: start(of: first + 2), to: end(of: first + 2))
        }
    }

    // MARK: - Chips

    /// How far a chip's name may shrink to fit; past that the chips take two rows.
    private static let minimumScale: CGFloat = 0.8
    /// The glass button's own side padding that a chip's name may use (its corners are round, its middle is free).
    private static let labelReach: CGFloat = 9

    /// The chips arrive left to right, after the speed below them.
    private func start(of index: Int) -> CGFloat { 0.42 + 0.06 * CGFloat(index) }
    private func end(of index: Int) -> CGFloat { min(1, 0.78 + 0.045 * CGFloat(index)) }

    private func chip(_ adjustment: StudioAdjustment) -> some View {
        chipButton(isOn: selected == adjustment) {
            selected = selected == adjustment ? nil : adjustment
        } label: {
            VStack(spacing: 3) {
                CueIconView(adjustment.icon, size: 20)
                chipName(Text(adjustment.title))
            }
        }
        .accessibilityLabel(Text(adjustment.spokenName))
        .accessibilityAddTraits(selected == adjustment ? .isSelected : [])
        .accessibilityIdentifier("studio.adjust.\(adjustment.rawValue)")
    }

    private var mirrorChip: some View {
        let isOn = session.prompter.isMirrored
        return chipButton(isOn: isOn) {
            session.prompter.isMirrored.toggle()
        } label: {
            VStack(spacing: 3) {
                CueIconView(.mirrorText, size: 20)
                chipName(Text("Mirror"))
            }
        }
        .accessibilityLabel(Text("Mirror text"))
        .accessibilityValue(Text(isOn ? "On" : "Off"))
        .accessibilityIdentifier("studio.adjust.mirror")
    }

    private var remoteChip: some View {
        chipButton(isOn: false, action: onRemote) {
            VStack(spacing: 3) {
                Image(systemName: "iphone.radiowaves.left.and.right")
                    .cueFont(17, weight: .semibold)
                    .frame(height: 20)
                    // Connected is the chip's yellow; with Differentiate Without Color on, a check says it too.
                    .overlay(alignment: .topTrailing) {
                        if isRemoteConnected, differentiateWithoutColor {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.fixed(9, weight: .bold))
                                .offset(x: 7, y: -3)
                        }
                    }
                chipName(Text(LocalizedStringResource(
                    "studio.remote", defaultValue: "Remote",
                    comment: "Studio's bar: the short name under the Remote Control chip's icon (one short word; Settings keeps the full name)."
                )))
            }
            .foregroundStyle(isRemoteConnected ? Palette.accText : Palette.ink)
        }
        .accessibilityLabel(Text("Remote Control"))
        .accessibilityValue(Text(remoteStatus))
        .accessibilityIdentifier("prompter.remoteButton")
    }

    private var moreChip: some View {
        chipButton(isOn: false, action: onMore) {
            VStack(spacing: 3) {
                Text("Aa").cueFont(17, weight: .semibold).frame(height: 20)
                chipName(Text("More"))
            }
        }
        .accessibilityLabel(Text("Display settings"))
        .accessibilityIdentifier("prompter.displayButton")
    }

    /// A chip's name, on one line, shrunk when it doesn't fit (to `minimumScale` at most: past that the bar takes two rows). At the
    /// accessibility sizes a name that fits whole keeps its own width in every measure of the bar, so a narrower one never leaves it marked
    /// as cut (Xcode's audit read "Remote" so on a 393 pt screen, drawn whole).
    @ViewBuilder
    private func chipName(_ name: Text) -> some View {
        if typeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                name.fixedSize()
                name.lineLimit(1).minimumScaleFactor(Self.minimumScale)
            }
            .cueFont(.caption2, weight: .semibold)
        } else {
            name.cueFont(.caption2, weight: .semibold).lineLimit(1).minimumScaleFactor(Self.minimumScale)
        }
    }

    /// One chip: the system's Liquid Glass button, prominent and white when on (a chip is never yellow: yellow is the screen's action).
    @ViewBuilder
    private func chipButton(isOn: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        let content = label()
            .foregroundStyle(isOn ? Palette.chipOnInk : Palette.ink)
            // A chip's name is a small label: it grows to the second accessibility size, more than twice its size, as the other small
            // labels do (§53). At the third, "Remote" would shrink below what reads whole in a third of a 6.1-inch screen.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .frame(maxWidth: .infinity, minHeight: 40)
            .padding(.horizontal, -Self.labelReach)
        Group {
            if isOn {
                Button(action: action) { content }
                    .buttonStyle(.glassProminent)
                    .tint(Palette.chipOn)
            } else {
                Button(action: action) { content }
                    .buttonStyle(.glass)
            }
        }
        .buttonBorderShape(.roundedRectangle(radius: 16))
    }
}
