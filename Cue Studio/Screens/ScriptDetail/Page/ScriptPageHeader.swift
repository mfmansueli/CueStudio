//
//  ScriptPageHeader.swift
//  Cue Studio
//

import SwiftUI

/// The title (a field, 27 pt). How long the script is lives in the length bar (`ScriptLengthBar`), once, not here too. The same while
/// the AI writes (only the title can't be edited then), so the page doesn't move when it ends; its Stop is in the state strip. While the
/// AI writes, its title arrives word by word out of the light (`WordsFromLight`, over the field, which keeps the room). A letter typed
/// here redraws only this header (`ScriptDetailViewModel.pageTitle`); the page hears of it through `onEdit`.
struct ScriptPageHeader: View {
    @Binding var title: String
    let isWriting: Bool
    var focus: FocusState<ScriptPageFocus?>.Binding
    let onSubmitTitle: () -> Void
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The AI's title is arriving (once it is written, it is the field's again).
    private var arrivesTitle: Bool { isWriting && !title.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // "Untitled" in ink2, as every placeholder in Cue: the system's own grey read 2.4:1 on the page (11/11/2026).
            TextField("Untitled", text: $title, prompt: Text("Untitled").foregroundStyle(Palette.ink2), axis: .vertical)
                .cueFont(27, weight: .bold)
                .foregroundStyle(Palette.ink)
                .tint(Palette.accText)
                .focused(focus, equals: .title)
                // VoiceOver says what the field is, not its placeholder; Voice Control also answers to the placeholder it shows.
                .accessibilityLabel(Text("Title"))
                .accessibilityInputLabels([Text("Title"), Text("Untitled")])
                .submitLabel(.next)
                .onSubmit(onSubmitTitle)
                .disabled(isWriting)
                .opacity(arrivesTitle ? 0 : 1)
                .overlay(alignment: .topLeading) {
                    if arrivesTitle {
                        WordsFromLight(text: title, font: .cue(27, weight: .bold, for: dynamicTypeSize), color: Palette.ink, stagger: 0.09)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityIdentifier("page.titleField")
        }
        .onChange(of: title) { _, _ in onEdit() }
    }
}
