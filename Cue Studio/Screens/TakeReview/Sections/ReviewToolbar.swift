//
//  ReviewToolbar.swift
//  Cue Studio
//

import SwiftUI

/// The top of a take's review (6.3), in the system's navigation bar over the video: back, the title "TAKE 2 OF 3 ✦" (a menu: the
/// other takes of the video and ✦ Suggest best), and the star that makes this the best take (it jumps and throws sparks,
/// `BestTakeSparkles`) with the bin, grouped in one glass capsule as the system does.
struct ReviewToolbar: ToolbarContent {
    let take: Take
    /// "TAKE 2 OF 3", or "TAKE 1" for a video with only this take.
    let placeLabel: String
    let onBack: () -> Void
    let onToggleBest: () -> Void
    let onDelete: () -> Void
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?
    var onSuggest: (() -> Void)?
    /// Counts the times a take was made the best here: the star's sparks fly at each.
    var bestBursts = 0
    /// The video is exporting: the star and the bin wait (the take stays as it is until the export ends or is cancelled).
    var isExporting = false

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: onBack) { Image(systemName: "chevron.backward") }
                .accessibilityLabel(Text("Back"))
                .accessibilityIdentifier("review.backButton")
        }
        ToolbarItem(placement: .principal) {
            takeMenu
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(action: onToggleBest) {
                Image(systemName: take.isBest ? "star.fill" : "star")
                    .symbolSwap(value: take.isBest)
                    // Choosing the best take is a small win: the star gives a small bounce as it changes.
                    .symbolEffect(.bounce, value: take.isBest ? 1 : 0)
                    .foregroundStyle(take.isBest ? Palette.acc : Palette.ink)
                    .overlay { BestTakeSparkles(trigger: bestBursts) }
            }
            .accessibilityLabel(Text("Best take"))
            .accessibilityValue(Text(take.isBest ? "On" : "Off"))
            .accessibilityIdentifier("review.bestButton")
            .disabled(isExporting)
            Button(action: onDelete) { Image(systemName: "trash") }
                .accessibilityLabel(Text("Delete take"))
                // Voice Control: "Delete" is enough by voice.
                .accessibilityInputLabels([Text("Delete"), Text("Delete take")])
                .accessibilityIdentifier("review.deleteButton")
                .disabled(isExporting)
        }
    }

    /// "TAKE 2 OF 3 ✦" as the bar's title: it opens the neighbours (the swipe still goes to them too) and Suggest best.
    private var takeMenu: some View {
        Menu {
            if let onPrevious { Button("Previous take", systemImage: "chevron.backward", action: onPrevious) }
            if let onNext { Button("Next take", systemImage: "chevron.forward", action: onNext) }
            if let onSuggest { Button("Suggest best", systemImage: "sparkles", action: onSuggest) }
        } label: {
            HStack(spacing: 5) {
                Text(placeLabel)
                if onSuggest != nil { Text(verbatim: "✦").foregroundStyle(Palette.aiText) }
                if hasChoices {
                    Image(systemName: "chevron.down")
                        .cueFont(.caption2, weight: .bold)
                        .foregroundStyle(Palette.ink2)
                }
            }
            .monoFont(.subheadline, weight: .bold)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            // "OPNAME 2 VAN 5" shrinks a little rather than lose letters between the bar's buttons (owner, 02/11/2026).
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 14)
            .frame(minHeight: Metrics.hitTarget)
            // Glass like the bar's other controls: the title stays readable over any frame of the video.
            .glassEffect(.regular.interactive(), in: Capsule())
            .contentShape(Capsule())
        }
        .disabled(!hasChoices)
        // The bar's title keeps to the bar past the largest standard size; held at an accessibility text size, it shows large.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text(placeLabel))
        .accessibilityShowsLargeContentViewer { Text(verbatim: placeLabel) }
        .accessibilityIdentifier("review.takeLabel")
    }

    private var hasChoices: Bool {
        onPrevious != nil || onNext != nil || onSuggest != nil
    }
}
