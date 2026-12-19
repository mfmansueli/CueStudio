//
//  TakesEmptyHalf.swift
//  Cue Studio
//

import SwiftUI

/// Why the half picked shows nothing (6.2), in the app's one empty state (`EmptyState`, as on Scripts), with the way on: every video
/// finished ("Nothing waiting", ● Record), nothing finished yet, a network with nothing in this half ("Show all networks"), the yellow chip with
/// nothing in it ("Show every video"), and a search with no title ("No matches", "Clear search").
struct TakesEmptyHalf: View {
    let emptiness: TakesViewModel.Emptiness
    let shelf: TakeShelf
    let onRecord: () -> Void
    let onShowAll: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// A search with no title at the accessibility sizes: the keyboard is up, and with the mark and the usual room above it "Clear search"
    /// was under the keyboard (390 × 844, every language).
    private var fitsAboveTheKeyboard: Bool { emptiness == .search && dynamicTypeSize.isAccessibilitySize }

    /// Above the keyboard the words and Clear search stop growing at this size: at the largest, with the message on two lines and Clear
    /// search on two (French, Italian, Dutch), the button went under the keyboard of a 390 × 844 iPhone.
    static let largestTypeAboveTheKeyboard = DynamicTypeSize.accessibility2

    private var largestType: DynamicTypeSize { fitsAboveTheKeyboard ? Self.largestTypeAboveTheKeyboard : .accessibility5 }

    var body: some View {
        Group {
            switch emptiness {
            case .nothingToFinish:
                EmptyState(
                    icon: .takes, title: "Nothing waiting", message: "Every video is finished. Record something new?",
                    actionTitle: "Record", actionDot: Palette.record, action: onRecord, accessibilityPrefix: prefix
                )
            case .nothingShared:
                EmptyState(
                    icon: .takes, title: "Nothing finished yet", message: "Videos you save or share land here, by date.",
                    accessibilityPrefix: prefix
                )
            case .network(let platform) where shelf == .toFinish:
                EmptyState(
                    title: "No \(platform.label) videos to finish", message: "Pick another network, or see them all.",
                    actionTitle: "Show all networks", action: onShowAll, accessibilityPrefix: prefix
                )
            case .network(let platform):
                EmptyState(
                    title: "No \(platform.label) videos finished yet", message: "Pick another network, or see them all.",
                    actionTitle: "Show all networks", action: onShowAll, accessibilityPrefix: prefix
                )
            case .scope:
                EmptyState(
                    title: shelf == .toFinish ? "Nothing to finish here" : "Nothing finished here",
                    message: "Clear the filter to see every video.", actionTitle: "Show every video", action: onShowAll,
                    accessibilityPrefix: prefix
                )
            case .search:
                EmptyState(
                    icon: fitsAboveTheKeyboard ? nil : .star, title: "No matches", message: "Try another word.", actionTitle: "Clear search",
                    action: onShowAll, accessibilityPrefix: prefix
                )
            }
        }
        .padding(.top, fitsAboveTheKeyboard ? 8 : 40)
        .padding(.bottom, 40)
        .dynamicTypeSize(...largestType)
    }

    private let prefix = "takes.emptyHalf"
}
