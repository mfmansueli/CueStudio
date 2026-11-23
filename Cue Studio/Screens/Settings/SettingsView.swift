//
//  SettingsView.swift
//  Cue Studio
//

import SwiftUI

/// Settings (11.1): how the app behaves. Create first (each row says what is set: "Front · 1080p", "Voice"), then Your Cue, General,
/// Pro and About, as a grouped list with a search that finds the rows themselves. The title is the system's large one, which folds into
/// the navigation bar as the list scrolls, and the search is the list's first row, so it scrolls away with it. Every page it opens is
/// pushed (`SettingsRoute`).
struct SettingsView: View {
    @Environment(PreferencesService.self) private var preferences
    @Environment(ToastService.self) private var toast

    @State private var query = ""
    @State private var confirmsReset = false

    var body: some View {
        @Bindable var preferences = preferences
        let bindings = SettingsBindings(prompter: $preferences.prompter, camera: $preferences.camera)
        // One list for the field and what it finds: the field stays the same while typing, so the keyboard never drops. (The
        // system's `.searchable` collapses the title and brings a keyboard-sized bar.)
        List {
            Section {
                SettingsSearchField(text: $query)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rootSections(bindings)
            } else {
                SettingsSearchResults(query: query, bindings: bindings)
            }
        }
        .cueGroupedList()
        // The field right under the title, where the other tabs start their first card.
        .contentMargins(.top, 0, for: .scrollContent)
        .confirmsDataErase()
        .cueActionSheet(
            isPresented: $confirmsReset,
            message: "Camera, microphone, quality, format and teleprompter go back to Cue's defaults. Your scripts, takes and edits stay.",
            actionTitle: "Reset my setup", actionIdentifier: "creatorSetup.confirmResetButton"
        ) {
            preferences.resetCreatorSetup()
            toast.show(String(localized: "Back to Cue's defaults"))
        }
        .navigationTitle("Settings")
        // The title on the bar's own row, as high as the other tabs' (owner, 30/10/2026).
        .toolbarTitleDisplayMode(.inlineLarge)
        .navigationDestination(for: SettingsRoute.self) { SettingsDestination(route: $0, bindings: bindings) }
    }

    @ViewBuilder
    private func rootSections(_ bindings: SettingsBindings) -> some View {
        section(String(localized: "Create"), [.recording, .prompter, .remote], bindings, footer: String(localized: "Set it up once. Every recording starts from here."))
        section(String(localized: "Your Cue"), [.myCueVoice, .personalize], bindings)
        section(String(localized: "General"), [.languageRegion, .notifications, .privacy], bindings)
        section(String(localized: "Pro"), [.cuePro, .restorePurchases, .redeemCode], bindings)
        section(String(localized: "About"), [.contactSupport, .privacyPolicy, .termsOfUse, .acknowledgements, .version], bindings)
        // One button, with one line under it saying what goes back and what stays (owner, 09/11/2026).
        Section {
            Button("Reset my setup") { confirmsReset = true }
                .buttonStyle(.cueDestructiveTinted())
                .accessibilityIdentifier("creatorSetup.resetButton")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        } footer: {
            Text("Camera, microphone, quality, format and teleprompter go back to Cue's defaults. Your scripts, takes and edits stay.")
        }
    }

    private func section(_ title: String, _ entries: [SettingsEntry], _ bindings: SettingsBindings, footer: String? = nil) -> some View {
        Section {
            SettingsEntryRows(entries: entries, bindings: bindings)
        } header: {
            CueSectionHeader(verbatim: title)
        } footer: {
            if let footer { Text(footer) }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { SettingsView() }
        .previewEnvironment()
}
#endif
