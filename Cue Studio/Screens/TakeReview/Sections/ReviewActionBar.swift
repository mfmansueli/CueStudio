//
//  ReviewActionBar.swift
//  Cue Studio
//

import SwiftUI

/// Edit (or Continue, when an edit is open) · Retake · Save · Script as four glass tiles (icon over name, 54 pt high), and below, the screen's one yellow
/// action: **Share to universe**. A video recorded in parts (`ReviewPartsState`): Next part takes the Script tile's place while the script has
/// more to read; until an edit puts the parts together, the tiles are Next part (or Script, once nothing is left to record) · Retake and the
/// yellow action is **Edit video · N parts**: a part stays in Cue (Save and Share wait for the whole video; decision A). Save turns, while it
/// works, and shows a green ✓ "Saved" for a moment once the video is in Photos. At the accessibility text sizes the tiles go two by two and
/// grow with their names (up to two lines each).
struct ReviewActionBar: View {
    let runningAction: TakeReviewViewModel.ExportAction?
    /// The video this take is a part of: which tiles show, and what the yellow action is.
    var parts: ReviewPartsState?
    /// Next part: the camera, with the text at what is still to record.
    var onNextPart: (() -> Void)?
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
            if stage == .apart, let parts {
                Button(action: onEdit ?? {}) {
                    HStack(spacing: 8) {
                        Image(systemName: "scissors")
                        // The number of parts is what the button says: the two lines of a primary at the accessibility sizes cut German
                        // to "Video bearbeiten…", so these words take the lines they need there.
                        Text("Edit video · \(parts.partCount) parts")
                            .lineLimit(isLargeText ? nil : 1)
                    }
                }
                .buttonStyle(.cuePrimary(.large))
                .shadow(color: Palette.acc.opacity(0.3), radius: 18)
                .accessibilityIdentifier("review.editVideoButton")
            } else {
                shareButton
            }
        }
        .disabled(runningAction != nil)
    }

    private var stage: ReviewPartsState.Stage { parts?.stage ?? .whole }

    private var shareButton: some View {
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

    @ViewBuilder private var tiles: some View {
        if stage == .apart {
            if (parts?.toRecord ?? 0) > 0 { nextPartTile } else { scriptTile }
            retakeTile
        } else {
            tile(editTitle, systemImage: "scissors", identifier: "review.editButton", isEnabled: onEdit != nil, action: onEdit ?? {})
            retakeTile
            tile(
                justSaved ? String(localized: "Saved") : String(localized: "Save"), systemImage: "arrow.down.to.line", identifier: "review.saveButton",
                isRunning: runningAction == .save, isDone: justSaved, action: onSave
            )
            if stage == .moreToRead || (stage == .together && (parts?.toRecord ?? 0) > 0) { nextPartTile } else { scriptTile }
        }
    }

    @ViewBuilder private var retakeTile: some View {
        if let onRetake {
            tile(String(localized: "Retake"), systemImage: "arrow.clockwise", identifier: "review.retakeButton", action: onRetake)
        }
    }

    private var scriptTile: some View {
        tile(
            String(localized: "Script"), systemImage: "doc.text", identifier: "review.scriptButton",
            isEnabled: onScript != nil, action: onScript ?? {}
        )
    }

    /// Says what it does to VoiceOver: "Next part" alone could be a part to play.
    @ViewBuilder private var nextPartTile: some View {
        if let onNextPart {
            tile(
                String(localized: "Next part"), systemImage: "record.circle", identifier: "review.nextPartButton",
                accessibilityName: String(localized: "Record what's left"), action: onNextPart
            )
        }
    }

    private func tile(
        _ title: String, systemImage: String, identifier: String, isRunning: Bool = false, isDone: Bool = false, isEnabled: Bool = true,
        accessibilityName: String? = nil, action: @escaping () -> Void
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
                Group {
                    if isLargeText {
                        // Two lines between its words, never inside one: a plain two-line Text split "Bearbeite-n" (German),
                        // "Enregistre-r" (French) and "Manuskrip-t" (Danish) at the largest size (19/12/2026).
                        WholeWordsLabel(text: title, minimumScale: 0.75)
                    } else {
                        Text(title).multilineTextAlignment(.leading)
                    }
                }
                .cueFont(12.5, weight: .semibold)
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
        .accessibilityLabel(Text(accessibilityName ?? title))
        .accessibilityIdentifier(identifier)
    }
}
