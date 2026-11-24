//
//  ReviewActionBar.swift
//  Cue Studio
//

import SwiftUI

/// Edit (or Continue, when an edit is open) · Retake · Save · Script as four glass tiles (icon over name, 54 pt high), and below, the screen's one yellow
/// action: **Share to universe**. Save turns, while it works, and shows a green ✓ "Saved" for a moment once the video is in Photos. At the
/// accessibility text sizes the tiles go two by two and grow with their names (up to two lines each).
struct ReviewActionBar: View {
    let runningAction: TakeReviewViewModel.ExportAction?
    /// Share glows for a moment after "Ready, I'll post later": it is the next step.
    var glowsShare = false
    /// The video just reached Photos: Save shows its ✓.
    var justSaved = false
    /// "Continue" when an edit is waiting, "Edit" otherwise.
    let editTitle: String
    var onEdit: (() -> Void)?
    /// Nil for a video imported from Photos: no Retake.
    var onRetake: (() -> Void)?
    let onSave: () -> Void
    /// The take's script, when it has one.
    var onScript: (() -> Void)?
    let onShare: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 14) {
            if isLargeText {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) { tiles }
            } else {
                HStack(spacing: 8) { tiles }
            }
            Button(action: onShare) {
                HStack(spacing: 8) {
                    if runningAction == .render {
                        ProgressView().tint(Palette.accInk)
                    } else {
                        Image(systemName: "square.and.arrow.up")
                    }
                    Text("Share to universe")
                }
            }
            .buttonStyle(.cuePrimary(.large))
            .shadow(color: Palette.acc.opacity(glowsShare ? 0.7 : 0.3), radius: glowsShare ? 22 : 18)
            .animation(.easeInOut(duration: 0.4), value: glowsShare)
            .accessibilityIdentifier("review.shareButton")
        }
        .disabled(runningAction != nil)
    }

    @ViewBuilder private var tiles: some View {
        tile(editTitle, systemImage: "scissors", identifier: "review.editButton", isEnabled: onEdit != nil, action: onEdit ?? {})
        if let onRetake {
            tile(String(localized: "Retake"), systemImage: "arrow.clockwise", identifier: "review.retakeButton", action: onRetake)
        }
        tile(
            justSaved ? String(localized: "Saved") : String(localized: "Save"), systemImage: "arrow.down.to.line", identifier: "review.saveButton",
            isRunning: runningAction == .save, isDone: justSaved, action: onSave
        )
        tile(
            String(localized: "Script"), systemImage: "doc.text", identifier: "review.scriptButton",
            isEnabled: onScript != nil, action: onScript ?? {}
        )
    }

    private func tile(
        _ title: String, systemImage: String, identifier: String, isRunning: Bool = false, isDone: Bool = false, isEnabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Group {
                    if isRunning {
                        ProgressView().tint(Palette.ink)
                    } else if isDone {
                        Image(systemName: "checkmark.circle.fill")
                            .cueFont(19, weight: .semibold)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.black, Palette.success)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    } else {
                        Image(systemName: systemImage).cueFont(17, weight: .semibold)
                    }
                }
                .frame(height: isLargeText ? nil : 20)
                Text(title)
                    .cueFont(12.5, weight: .semibold)
                    .lineLimit(isLargeText ? 2 : nil)
                    .multilineTextAlignment(isLargeText ? .center : .leading)
                    .contentTransition(.opacity)
            }
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, isLargeText ? 8 : 0)
            .frame(minHeight: isLargeText ? 54 : nil)
            .frame(height: isLargeText ? nil : 54)
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(identifier)
    }
}
