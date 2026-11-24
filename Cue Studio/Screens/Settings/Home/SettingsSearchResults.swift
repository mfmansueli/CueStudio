//
//  SettingsSearchResults.swift
//  Cue Studio
//

import SwiftUI

/// What the search finds, as sections of Settings' list under its field: the rows themselves, grouped by where they live
/// ("Prompter › Rigs"), or the system's empty state.
struct SettingsSearchResults: View {
    let query: String
    let bindings: SettingsBindings

    var body: some View {
        // A row this device doesn't have (the app icon on a Mac) isn't found.
        let groups = SettingsSearchGroup.results(for: query) { $0.isOffered() }
        if groups.isEmpty {
            Section {
                ContentUnavailableView {
                    Text("No results for “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”").cueFont(.headline, weight: .semibold)
                } description: {
                    Text("Try another word, like speed or mirror.")
                }
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("settings.noResults")
            }
        } else {
            ForEach(groups) { group in
                Section {
                    SettingsEntryRows(entries: group.entries, bindings: bindings)
                } header: {
                    CueSectionHeader(verbatim: group.path)
                }
            }
        }
    }
}
