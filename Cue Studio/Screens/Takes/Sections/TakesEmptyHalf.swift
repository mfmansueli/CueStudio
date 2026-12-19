//
//  TakesEmptyHalf.swift
//  Cue Studio
//

import SwiftUI

/// Why the half picked shows nothing (6.2), in the app's one empty state (`EmptyState`, as on Scripts), with the way on: every video
/// shared ("Nothing waiting", ● Record), nothing shared yet, a network with nothing in this half ("Show all networks"), the yellow chip with
/// nothing in it ("Show every video"), and a search with no title ("No matches", "Clear search").
struct TakesEmptyHalf: View {
    let emptiness: TakesViewModel.Emptiness
    let shelf: TakeShelf
    let onRecord: () -> Void
    let onShowAll: () -> Void

    var body: some View {
        Group {
            switch emptiness {
            case .nothingToFinish:
                EmptyState(
                    icon: .takes, title: "Nothing waiting", message: "Every video is shared. Record something new?",
                    actionTitle: "Record", actionDot: Palette.record, action: onRecord, accessibilityPrefix: prefix
                )
            case .nothingShared:
                EmptyState(icon: .takes, title: "Nothing shared yet", message: "Videos you post land here, by date.", accessibilityPrefix: prefix)
            case .network(let platform) where shelf == .toFinish:
                EmptyState(
                    title: "No \(platform.label) videos to finish", message: "Pick another network, or see them all.",
                    actionTitle: "Show all networks", action: onShowAll, accessibilityPrefix: prefix
                )
            case .network(let platform):
                EmptyState(
                    title: "No \(platform.label) videos shared yet", message: "Pick another network, or see them all.",
                    actionTitle: "Show all networks", action: onShowAll, accessibilityPrefix: prefix
                )
            case .scope:
                EmptyState(
                    title: shelf == .toFinish ? "Nothing to finish here" : "Nothing shared here",
                    message: "Clear the filter to see every video.", actionTitle: "Show every video", action: onShowAll,
                    accessibilityPrefix: prefix
                )
            case .search:
                EmptyState(
                    title: "No matches", message: "Try another word.", actionTitle: "Clear search", action: onShowAll,
                    accessibilityPrefix: prefix
                )
            }
        }
        .padding(.vertical, 40)
    }

    private let prefix = "takes.emptyHalf"
}
