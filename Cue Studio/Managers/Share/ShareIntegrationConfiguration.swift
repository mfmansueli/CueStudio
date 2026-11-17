//
//  ShareIntegrationConfiguration.swift
//  Cue Studio
//

import Foundation

/// The IDs the platform integrations need, read from Info.plist. While one is empty, its integration is off and the destination
/// uses a fallback, never a pretend delivery. See `SHARING.md` for where each value comes from.
nonisolated struct ShareIntegrationConfiguration: Equatable, Sendable {
    /// TikTok for Developers › the app's Client key (`TikTokClientKey`).
    var tikTokClientKey: String?
    /// A universal link of Cue's, registered as the redirect URI of the TikTok app; Share Kit calls back through it
    /// (`TikTokShareRedirectURI`).
    var tikTokRedirectURI: String?
    /// The Meta app ID that Instagram's hand-off asks for (`MetaAppID`).
    var metaAppID: String?
    /// Enables all integration routes. It stays off in production while individual routes are validated separately.
    var integrationsEnabled: Bool
    /// A device test can exercise Instagram without switching the other destinations away from the share sheet.
    var instagramOnly: Bool
    /// Device validation can exercise TikTok without enabling the other unvalidated destinations.
    var tikTokOnly: Bool
    /// Reels can ship independently after its device test; Stories and the other integrations remain on phase A.
    var instagramReelsEnabled: Bool

    /// What the shipping app uses: false in phase A.
    static let integrationsEnabled = false
    static let instagramReelsEnabled = true

    init(
        tikTokClientKey: String? = nil, tikTokRedirectURI: String? = nil, metaAppID: String? = nil,
        integrationsEnabled: Bool = true, instagramOnly: Bool = false, tikTokOnly: Bool = false, instagramReelsEnabled: Bool = false
    ) {
        self.integrationsEnabled = integrationsEnabled
        self.instagramOnly = instagramOnly
        self.tikTokOnly = tikTokOnly
        self.instagramReelsEnabled = instagramReelsEnabled
        self.tikTokClientKey = Self.clean(tikTokClientKey)
        self.tikTokRedirectURI = Self.clean(tikTokRedirectURI)
        self.metaAppID = Self.clean(metaAppID)
    }

    /// Share Kit needs both: the client key (the SDK reads it from Info.plist) and the redirect URI.
    var isTikTokConfigured: Bool { tikTokClientKey != nil && tikTokRedirectURI != nil }
    var isInstagramConfigured: Bool { metaAppID != nil }

    static func fromBundle(_ bundle: Bundle = .main) -> ShareIntegrationConfiguration {
        func value(_ key: String) -> String? { bundle.object(forInfoDictionaryKey: key) as? String }
        #if DEBUG
        let instagramDeviceTest = ProcessInfo.processInfo.arguments.contains("-testInstagramShare")
        let tikTokDeviceTest = ProcessInfo.processInfo.arguments.contains("-testTikTokShare")
        #else
        let instagramDeviceTest = false
        let tikTokDeviceTest = false
        #endif
        return ShareIntegrationConfiguration(
            tikTokClientKey: value("TikTokClientKey"), tikTokRedirectURI: value("TikTokShareRedirectURI"), metaAppID: value("MetaAppID"),
            integrationsEnabled: Self.integrationsEnabled || instagramDeviceTest || tikTokDeviceTest,
            instagramOnly: instagramDeviceTest, tikTokOnly: tikTokDeviceTest,
            instagramReelsEnabled: Self.instagramReelsEnabled
        )
    }

    /// Empty, blank and unexpanded build settings (`$(NAME)`) all mean "not set".
    private static func clean(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty, !trimmed.hasPrefix("$(") else {
            return nil
        }
        return trimmed
    }
}
