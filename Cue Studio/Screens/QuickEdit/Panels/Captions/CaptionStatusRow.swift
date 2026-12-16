//
//  CaptionStatusRow.swift
//  Cue Studio
//

import SwiftUI

/// Where listening is ("Listening to your take… 35%") with Stop, or why there are no captions
/// ("No speech found in this take.") with Try again when it may work next time.
struct CaptionStatusRow: View {
    let viewModel: QuickEditViewModel

    var body: some View {
        if let message = viewModel.captions.captionState.message {
            HStack(spacing: 10) {
                if viewModel.captions.captionState.isWorking {
                    ProgressView().controlSize(.small).tint(Palette.ink)
                }
                Text(message)
                    .font(.system(.footnote))
                    .foregroundStyle(Palette.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("edit.captionsStatus")
                if viewModel.captions.captionState.isWorking {
                    CaptionStatusButton(
                        label: String(localized: "Stop"), identifier: "edit.captionsStopButton", action: viewModel.captions.cancelCaptions
                    )
                } else if viewModel.captions.captionState.canRetry {
                    CaptionStatusButton(label: String(localized: "Try again"), identifier: "edit.captionsRetryButton") {
                        viewModel.captions.retryCaptions()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .editorCard()
        }
    }
}
