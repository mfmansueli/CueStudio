//
//  TranslationStatusRow.swift
//  Cue Studio
//

import SwiftUI

/// Where translating the captions is ("Translating on your iPhone…") with Stop, or why they weren't ("This iPhone can’t translate…").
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
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .editorCard()
        }
    }
}
