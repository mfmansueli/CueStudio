//
//  TakesWaitingRow.swift
//  Cue Studio
//

import SwiftUI

/// Waiting over a month, closed (6.2): videos to finish no one touched for over thirty days wait at the end of To finish as one row,
/// "Show these videos" ("Show this video" for one; the title above says how many) and "Not touched since before Nov 17", which opens
/// them on their own screen. What is moving stays on top.
struct TakesWaitingRow: View {
    let total: Int
    let since: Date
    /// In the list the row is its section's card (`cardRowSurface`); in the grid it draws its own.
    var inList = false
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(total == 1 ? String(localized: "Show this video") : String(localized: "Show these videos"))
                        .cueFont(.body, weight: .semibold)
                        .foregroundStyle(Palette.ink)
                    Text("Not touched since before \(TakeDateLabel.short(since))")
                        .cueFont(.footnote)
                        .foregroundStyle(Palette.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .cueFont(.footnote, weight: .semibold)
                    .foregroundStyle(Palette.ink3)
            }
            .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 14))
            .frame(minHeight: Metrics.hitTarget)
            .background { if !inList { card } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("takes.waiting")
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return shape.fill(Palette.surface).cardDepth(shape, edge: nil)
    }
}
