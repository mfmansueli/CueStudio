//
//  SettingsSearchField.swift
//  Cue Studio
//

import SwiftUI

/// The search of Settings (11.1): a 36 pt pill under the large title, a magnifier, "Search" and, once something is typed, a round ✕ that clears it.
struct SettingsSearchField: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").cueFont(14, weight: .medium).foregroundStyle(Palette.ink2)
                .accessibilityHidden(true)
            TextField("Search", text: $text)
                .cueFont(17)
                .foregroundStyle(Palette.ink)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("settings.searchField")
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").cueFont(16).foregroundStyle(Palette.ink3)
                        // The touch reaches about 44 pt round the ✕; the pill keeps its size.
                        .padding(13)
                        .contentShape(Rectangle())
                        .padding(-13)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minHeight: 38)
        .background(Color.white.opacity(0.1), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
    }
}
