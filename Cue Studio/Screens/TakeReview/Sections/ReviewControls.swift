//
//  ReviewControls.swift
//  Cue Studio
//

import SwiftUI

/// The review's panel under the video: the scrubber, what the take is, the actions, the export's cards and the line under Share.
///
/// A view of its own so SwiftUI builds it in its own body, never inside the review's: it works out the video's parts (`TakeParts`), and built
/// inside the review's body, under its chrome and the copies they make of the take, that ran the main thread out of stack on the iPhone 15 Pro
/// (18/12/2026, the review of a part after Redo this part: an EXC_BAD_ACCESS in the stack guard, 112 frames, no recursion; in Debug, and
/// Release keeps the same run-time-sized copies). The parts are worked out once per body and handed to what shows them.
struct ReviewControls: View {
    let take: Take
    let viewModel: TakeReviewViewModel
    let playback: ReviewPlayback
    let dotColor: Color
    let glowsShare: Bool
    let justSaved: Bool
    /// The network a queue left for later on this take ("Post to Reels next").
    let later: ShareDestination?
    let onTapVideo: () -> Void
    let onNextPart: () -> Void
    let onEdit: () -> Void
    /// Nil for an imported video: nothing to record again.
    let onRetake: (() -> Void)?
    let onSave: () -> Void
    let onScript: (() -> Void)?
    let onShare: () -> Void
    let onLater: () -> Void
    let onExportOptions: () -> Void

    var body: some View {
        let parts = viewModel.partsState
        VStack(alignment: .leading, spacing: 0) {
            ReviewScrubber(readProgress: { playback.progress }, duration: take.duration, onSeek: { playback.seek(to: $0, of: take.duration) })
                // Playing, the pause is a tap on the video, which VoiceOver doesn't reach: the playhead offers it.
                .accessibilityAction(named: playback.isPlaying ? Text("Pause") : Text("Play")) { onTapVideo() }
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 0.5).padding(.top, 14)
            ReviewInfoPanel(
                take: take, stage: viewModel.stage, isOnlySaved: viewModel.finish?.kind == .saved, lengthFit: viewModel.lengthFit(parts: parts),
                scriptVersion: viewModel.scriptVersionLabel, dotColor: dotColor, parts: parts
            )
                .padding(.top, 20)
            ReviewActionBar(
                runningAction: viewModel.runningAction, parts: parts, onNextPart: onNextPart,
                glowsShare: glowsShare,
                justSaved: justSaved,
                editTitle: viewModel.hasOpenEdit ? String(localized: "Continue") : String(localized: "Edit"),
                onEdit: onEdit,
                onRetake: onRetake,
                onSave: onSave,
                onScript: onScript,
                onShare: onShare
            )
            .padding(.top, 22)
            exportCards
            if parts?.stage == .apart {
                // A part stays in Cue (decision A): nothing to export or count until the parts are one video.
                Text("Kept in Takes")
                    .textCase(.uppercase)
                    .monoFont(size: 10.5, weight: .heavy)
                    .foregroundStyle(Palette.ink2)
                    .frame(minHeight: Metrics.hitTarget)
                    .accessibilityIdentifier("review.keptInTakes")
            } else {
                exportFooter
            }
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 6)
    }

    /// The export's progress, its failure or its stop, and the Photos permission refused.
    @ViewBuilder private var exportCards: some View {
        if let progress = viewModel.exportProgress {
            ExportProgressCard(progress: progress, mode: viewModel.exportMode).padding(.top, 10)
        } else if let failure = viewModel.exportFailure {
            ExportFailedCard(
                failure: failure, onRetry: { Task { await viewModel.retryFailedExport() } }, onClose: viewModel.dismissExportFailure
            )
            .padding(.top, 10)
        } else if viewModel.exportStopped {
            ExportStoppedCard(onSave: onSave, onClose: viewModel.dismissStoppedExport).padding(.top, 10)
        }
        if viewModel.photosDenied {
            PhotosDeniedCard { viewModel.photosDenied = false }.padding(.top, 10)
        }
    }

    /// The free exports, the queue's next network and what the video is made with.
    private var exportFooter: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReviewExportFooter(
                label: viewModel.exportLabel, showsGoPro: viewModel.exportsLeft != nil,
                later: later,
                onLater: onLater,
                left: viewModel.exportsLeft, total: viewModel.freeExportLimit,
                // The calm Pro is for when the free exports are gone; with some left it is just browsing.
                onGoPro: { viewModel.paywall = viewModel.exportsExhausted ? .export : .profile }
            )
            .padding(.top, 4)
            // Save goes straight to Photos: what it is made with is one quiet tap away, the same options as Share's (D11).
            ExportOptionsLine(summary: viewModel.outputSummary(for: (viewModel.videoTake ?? take).edit), identifier: "review.exportOptions") {
                onExportOptions()
            }
            .frame(maxWidth: .infinity)
            .disabled(viewModel.runningAction != nil)
        }
    }
}
