//
//  AutoCaptionsPanel.swift
//  Cue Studio
//

import SwiftUI

/// Auto captions, before the take has any: the language spoken (a row that opens the list in place) and "Generate captions". Cue
/// listens on the iPhone and the list opens on the new lines. When nothing can be heard, the
/// lines can be written by hand.
struct AutoCaptionsPanel: View {
    @Bindable var viewModel: QuickEditViewModel
    /// The languages opened in place, under their row, the way Captions opens them.
    @State private var showsLanguages = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PanelFrame(viewModel: viewModel, panel: .autoCaptions) {
            languageRow
            if showsLanguages {
                PanelInlineList(
                    note: isAsked ? SpeechUnavailableReason.unknownLanguage.captionMessage : String(localized: "The language you speak in the video"),
                    options: [PanelOption(CueLanguage?.none, String(localized: "Automatic"), key: "automatic")]
                        + CueLanguage.allCases.map { PanelOption(Optional($0), $0.nativeName, key: $0.rawValue) },
                    selection: viewModel.edit.captionLanguage, identifier: "edit.autoCaptions.language"
                ) { language in
                    viewModel.captions.setCaptionLanguage(language)
                    showsLanguages = false
                }
            }
            if let conflict = viewModel.captions.captionLanguageConflict {
                PanelNote(text: conflict.message, tint: Palette.warnText)
                    .accessibilityIdentifier("edit.captionsLanguageNote")
            }
            // The list opened by itself says what is asked on top of it.
            if !(isAsked && showsLanguages) { CaptionStatusRow(viewModel: viewModel) }
            PanelButton(
                label: viewModel.captions.captionState.isWorking ? String(localized: "Listening…") : String(localized: "Generate captions"),
                systemImage: "sparkles", isPrimary: true, isEnabled: !viewModel.captions.captionState.isWorking && viewModel.isReady,
                identifier: "edit.captionsMakeButton"
            ) { viewModel.captions.makeCaptions() }
            if showsWriteByHand {
                PanelButton(
                    label: String(localized: "Write them myself"), systemImage: "pencil",
                    identifier: "edit.captionsWriteButton", action: viewModel.captions.writeCaptionsByHand
                )
            }
        }
        // Cue couldn't tell the language spoken: the list opens by itself, and the language tapped there makes the captions.
        .onChange(of: isAsked, initial: true) { _, isAsked in
            if isAsked { showsLanguages = true }
        }
    }

    private var isAsked: Bool { viewModel.captions.captionState == .unavailable(.unknownLanguage) }

    /// "Spoken language   Automatic ⌄": one row, the same as every other choice from a list; tapping opens the list under it.
    private var languageRow: some View {
        Button {
            Haptics.selection()
            showsLanguages.toggle()
        } label: {
            HStack(spacing: 8) {
                if dynamicTypeSize.isAccessibilitySize {
                    // At the accessibility text sizes the language goes under the name: side by side both broke mid-word.
                    VStack(alignment: .leading, spacing: 2) {
                        languageName
                        languageValue.multilineTextAlignment(.leading).lineLimit(nil)
                    }
                    .padding(.vertical, 8)
                    Spacer(minLength: 8)
                } else {
                    languageName
                    Spacer(minLength: 8)
                    // A language with its region ("English (United Kingdom)") reads whole on a small iPhone: on two lines, not cut.
                    languageValue.multilineTextAlignment(.trailing).lineLimit(2)
                }
                Image(systemName: "chevron.down")
                    .font(.editorGlyph(EditorGlyph.chip, weight: .bold))
                    .foregroundStyle(Palette.ink2)
                    .rotationEffect(.degrees(showsLanguages ? 180 : 0))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: Metrics.hitTarget)
            .editorCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(verbatim: viewModel.edit.captionLanguage?.nativeName ?? String(localized: "Automatic")))
        .accessibilityAddTraits(showsLanguages ? .isSelected : [])
        .accessibilityIdentifier("edit.autoCaptions.languageRow")
    }

    private var languageName: some View {
        Text("Spoken language").font(.system(.subheadline, weight: .semibold))
    }

    private var languageValue: some View {
        Text(verbatim: viewModel.edit.captionLanguage?.nativeName ?? String(localized: "Automatic"))
            .font(.system(.subheadline))
            .foregroundStyle(Palette.ink2)
    }

    /// Nothing could be heard: the lines can still be written.
    private var showsWriteByHand: Bool {
        switch viewModel.captions.captionState {
        case .noAudio, .noSpeech, .unavailable, .failed: true
        default: false
        }
    }
}
