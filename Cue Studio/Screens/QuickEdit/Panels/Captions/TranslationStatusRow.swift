//
//  TranslationStatusRow.swift
//  Cue Studio
//

import SwiftUI

/// Where translating the captions is ("Downloading Thai…", "Translating on your iPhone…") with Stop, or why they weren't ("Thai isn’t on
/// your iPhone yet…") with Download or Try again when it may work.
struct TranslationStatusRow: View {
    let viewModel: QuickEditViewModel

    var body: some View {
        if let message = viewModel.captions.translationState.message {
            HStack(spacing: 10) {
                if viewModel.captions.translationState.isWorking {
                    ProgressView().controlSize(.small).tint(Palette.ink)
                }
                Text(message)
                    .font(.system(.footnote))
                    .foregroundStyle(viewModel.captions.translationState.isWorking ? Palette.ink2 : Palette.warnText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("translation.status")
                if viewModel.captions.translationState.isWorking {
                    CaptionStatusButton(label: String(localized: "Stop"), identifier: "translation.stopButton") {
                        viewModel.captions.cancelTranslation()
                    }
                } else if let retry = viewModel.captions.translationState.retryLabel {
                    CaptionStatusButton(label: retry, identifier: "translation.retryButton") {
                        Task { await viewModel.captions.retryTranslation() }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .editorCard()
        }
    }
}
