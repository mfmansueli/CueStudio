//
//  SystemAppLanguageStore.swift
//  Cue Studio
//

import Foundation

/// Reads the interface language from the app's `AppleLanguages`, the list Settings › Cue › Language
/// edits. The system reads it at launch, so every launch is natively in that language: permission
/// prompts, system sheets, formats and right to left included.
///
/// The list holds the chosen language followed by the iPhone's languages. While it is set the
/// iPhone's list can't be read any other way, and Voice Following needs it.
final class SystemAppLanguageStore: AppLanguageStoring {
    nonisolated private static let key = "AppleLanguages"

    private let defaults: UserDefaults
    private let bundle: Bundle

    init(defaults: UserDefaults = .standard, bundle: Bundle = .main) {
        self.defaults = defaults
        self.bundle = bundle
    }

    /// Only the app's own domain: the global list is the iPhone's.
    private var override: [String]? {
        guard let domain = bundle.bundleIdentifier else { return nil }
        return defaults.persistentDomain(forName: domain)?[Self.key] as? [String]
    }

    var chosenLocalization: String? {
        guard let first = override?.first else { return nil }
        return Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: [first]).first
    }

    var systemLocalization: String {
        Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: systemLanguages).first
            ?? bundle.developmentLocalization ?? "en"
    }

    var systemLanguages: [String] {
        Self.systemLanguages(override: override)
    }

    /// The iPhone's languages, from any thread (Apple Intelligence's checks ask off the main actor).
    nonisolated static func systemLanguages(defaults: UserDefaults = .standard, bundle: Bundle = .main) -> [String] {
        systemLanguages(override: bundle.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0)?[key] as? [String] })
    }

    /// The list after Cue's own choice when one is set (`Locale.preferredLanguages` would put that choice first); the iPhone's list
    /// otherwise.
    nonisolated static func systemLanguages(override: [String]?) -> [String] {
        guard let override else { return Locale.preferredLanguages }
        return Array(override.dropFirst())
    }
}
