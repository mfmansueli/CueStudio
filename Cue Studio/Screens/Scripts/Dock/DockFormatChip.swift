//
//  DockFormatChip.swift
//  Cue Studio
//

import SwiftUI

/// The dock's Format chip: "Format ⌄", or the picked format's name; short of room, its symbol alone (with "AD" for a sponsored ad). It opens
/// the formats (`AppSheet.format`).
struct DockFormatChip: View {
    /// The row is short of room: the chip is tighter, and its symbol alone while the format is Auto.
    let isShort: Bool
    /// The row has the fewest words: the symbol alone even with a format picked (its name is in the sheet and VoiceOver's label).
    let isFewest: Bool
    /// The chip's touch height (the dock's row).
    let hitHeight: CGFloat

    @Environment(IdeaDraftService.self) private var ideaDraft
    @Environment(PresentationService.self) private var presentation

    /// Format's symbol where the row is short of room: the formats stacked to pick from (the owner's pick, 30/10/2026).
    static let symbol = "rectangle.stack"

    var body: some View {
        let isAuto = ideaDraft.formatChoice == .auto
        let shown = isAuto ? FormatChoice.formatLabel : ideaDraft.formatChoice.title
        let symbolOnly = isFewest || (isShort && isAuto)
        return Button { presentation.present(.format) } label: {
            IdeaCardChip(
                label: symbolOnly ? "" : shown,
                showsChevron: !symbolOnly, isTag: ideaDraft.formatChoice == .type(.ad) ? "AD" : nil, hitHeight: hitHeight,
                symbol: symbolOnly ? Self.symbol : nil, isTight: isShort
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Format, \(isAuto ? String(localized: "Auto") : ideaDraft.formatChoice.title)"))
        // Voice Control answers to what the chip shows ("Format", or the format's name).
        .accessibilityInputLabels([Text(verbatim: shown)] + (isAuto ? [] : [Text(verbatim: FormatChoice.formatLabel)]))
        .accessibilityShowsLargeContentViewer { Label(shown, systemImage: Self.symbol) }
        .accessibilityIdentifier("ideaCard.formatChip")
    }
}
