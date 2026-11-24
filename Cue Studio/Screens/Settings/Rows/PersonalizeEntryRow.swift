//
//  PersonalizeEntryRow.swift
//  Cue Studio
//

import SwiftUI

/// The rows of Settings › Personalize: the app icon, the topics, how alive the app feels, and the first video guide.
struct PersonalizeEntryRow: View {
    let entry: SettingsEntry

    @Environment(PersonalizationService.self) private var personalization
    @Environment(AppIconService.self) private var appIcon
    @Environment(CreatorProfileService.self) private var profile
    @Environment(FirstVoyageService.self) private var voyage
    @Environment(GuidanceGate.self) private var guidance

    @State private var showsTopics = false

    var body: some View {
        @Bindable var personalization = personalization
        content(personalization: $personalization)
            .accessibilityIdentifier("settings.\(entry.rawValue)")
    }

    @ViewBuilder
    private func content(personalization: Bindable<PersonalizationService>) -> some View {
        switch entry {
        case .appIcon:
            NavigationLink(value: SettingsRoute.appIcon) {
                SettingsValueLabel(title: entry.title, detail: entry.detail, value: appIcon.current.title)
            }
        case .topics:
            Button { showsTopics = true } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).foregroundStyle(Palette.ink)
                        if let detail = entry.detail { Text(detail).cueFont(.footnote).foregroundStyle(Palette.ink2) }
                    }
                    Spacer(minLength: 8)
                    Text("\(topicCount)").foregroundStyle(Palette.ink2)
                    Image(systemName: "chevron.forward").cueFont(.footnote, weight: .semibold).foregroundStyle(Palette.ink3).accessibilityHidden(true)
                }
                .frame(minHeight: Metrics.listRowContent)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .cueSheet(isPresented: $showsTopics) {
                VoiceEditorSheet(field: .topics)
            }
        case .autoTag:
            SettingsListToggle(title: entry.title, detail: entry.detail, isOn: personalization.autoTagsTopics)
        case .starrySky:
            Picker(entry.title, selection: personalization.sky) {
                ForEach(SkyDensity.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            .tint(Palette.ink2)
            .frame(minHeight: Metrics.listRowContent)
            .accessibilityValue(Text(personalization.sky.wrappedValue.label))
        case .celebrations:
            SettingsListToggle(title: entry.title, isOn: personalization.celebrations)
        case .haptics:
            SettingsListToggle(title: entry.title, isOn: personalization.haptics)
        case .firstVoyage:
            SettingsListToggle(
                title: entry.title, detail: voyage.canBeTurnedOn ? entry.detail : String(localized: "You finished your first voyage"),
                // Brought back by the creator: its tips may come again where something was closed this session.
                isOn: Binding(get: { voyage.isActive }, set: { isOn in
                    voyage.setOn(isOn)
                    if isOn { guidance.reopenPlaces() }
                })
            )
            .disabled(!voyage.canBeTurnedOn)
        default:
            EmptyView()
        }
    }

    private var topicCount: Int {
        profile.profile.topicCount
    }
}
