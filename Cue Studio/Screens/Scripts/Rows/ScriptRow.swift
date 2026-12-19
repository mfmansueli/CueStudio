//
//  ScriptRow.swift
//  Cue Studio
//

import SwiftUI

/// A script on the Scripts list (v29): its topic's bar in the colour of its world (grey until it has one), the title, a mono line ("● TIKTOK",
/// `ScriptRowLine`) and the one way forward for its state: "● REC" when it is ready, a "›" for a draft, "×3 ›" (its videos, in Takes) once
/// it has takes. A tap anywhere else on the row opens the script's page, whatever its state. While Scripts selects, the way forward gives
/// its place to nothing and the row starts with its selection mark (`ScriptSelectionMark`), inside the card.
struct ScriptRow: View {
    let script: Script
    let state: ScriptState
    let line: ScriptRowLine
    let videoCount: Int
    /// The name of the script's topic and the colour of its world; nil until it has one.
    let topic: (name: String, color: Color)?
    let showsTrailing: Bool
    /// Whether the script is picked while Scripts selects; nil when it doesn't.
    var isSelected: Bool?
    let onRecord: () -> Void
    let onTakes: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        // At the accessibility text sizes the title and its line take more lines instead of being cut short.
        let large = dynamicTypeSize.isAccessibilitySize
        HStack(spacing: 12) {
            if let isSelected {
                ScriptSelectionMark(isSelected: isSelected)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            ThemeRail(color: topic?.color ?? Palette.separator)
            VStack(alignment: .leading, spacing: 3) {
                Text(script.displayTitle)
                    .cueFont(15.5, weight: .medium)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(large ? 4 : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    // The bar is only seen: VoiceOver says the topic after the title.
                    .accessibilityValue(topic?.name ?? "")
                HStack(spacing: 6) {
                    PlatformDot(color: script.platform.tint, isSmall: true)
                    // The topic is the bar's color; with Differentiate Without Color on, its name is on the line too. Each piece isolated in
                    // Arabic (`BidiText`): the line starts with a Latin network, and "1 جزء" would lose its number to the piece beside it.
                    Text(verbatim: BidiText.list(line.values + (differentiateWithoutColor ? [topic?.name].compactMap(\.self) : [])))
                        .monoFont(size: 10, weight: .semibold)
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(large ? 2 : 1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(line.values.joined(separator: ", ")))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsTrailing { trailing }
        }
        .padding(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 12))
        .frame(minHeight: 58)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var trailing: some View {
        switch state {
        case .ready:
            RecPill(action: onRecord, accessibilityIdentifier: "row.recordButton")
        case .draft:
            // Only the arrow: the whole row opens the draft (the owner took "Continue" off, 30/10/2026).
            Image(systemName: "chevron.forward")
                .cueFont(14, weight: .semibold)
                .foregroundStyle(Palette.ink2)
                .accessibilityLabel(Text("Continue"))
                .accessibilityIdentifier("row.continue")
        case .recorded:
            Button(action: onTakes) {
                Text(verbatim: BidiText.reading("×\(videoCount) ›", rightToLeft: layoutDirection == .rightToLeft))
                    .cueFont(13.5, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .fixedSize()
                    // The 44 pt around the count, so it is a target of its own beside the row's tap.
                    .frame(minWidth: Metrics.hitTarget, minHeight: Metrics.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Takes"))
            .accessibilityValue(Text(verbatim: "\(videoCount)"))
            .accessibilityIdentifier("row.takes")
        }
    }
}

#if DEBUG
#Preview {
    List {
        ScriptRow(
            script: SampleScripts.lampReview, state: .ready,
            line: ScriptRowLine(
                script: SampleScripts.lampReview, state: .ready, takes: [], hasDraft: { _ in false }
            ),
            videoCount: 0, topic: ("Tech", Palette.World.sky), showsTrailing: true, onRecord: {}, onTakes: {}
        )
    }
    .previewEnvironment()
}
#endif
