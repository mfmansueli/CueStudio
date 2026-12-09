//
//  UltraConsentService.swift
//  Cue Studio
//

import Foundation

/// The creator's explicit permission for Ultra to send their request and voice preferences to Anthropic, apart from the Apple Intelligence switch:
/// allowing or revoking one never changes the other. Revoking stops any Ultra request from going out from then on, also one waiting between its
/// calls (`UltraScriptService` asks again before each). "Delete my Cue data" revokes it too (`DataEraserService`): the next Ultra script asks again.
@MainActor
@Observable
final class UltraConsentService {
    /// When the creator allowed it, for the disclosure version in the key: a new disclosure (what is sent changes, or how it is told) asks again.
    /// v2 (09/12/2026): the sheet says what is sent, to whom and what never goes, after App Review 5.1.1(i) and 5.1.2(i).
    static let key = "ultra.consent.v2"
    /// Permissions given to an older disclosure, removed when the service starts: they no longer allow anything.
    static let retiredKeys = ["ultra.consent.v1"]

    private(set) var grantedAt: Date?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { .now }) {
        self.defaults = defaults
        self.now = now
        for retired in Self.retiredKeys { defaults.removeObject(forKey: retired) }
        grantedAt = defaults.object(forKey: Self.key) as? Date
    }

    var isGranted: Bool { grantedAt != nil }

    /// "Allow" on the disclosure (`UltraConsentSheet`).
    func grant() {
        let date = now()
        grantedAt = date
        defaults.set(date, forKey: Self.key)
    }

    /// Turned off in Settings (or "Delete my Cue data"): nothing more is sent.
    func revoke() {
        grantedAt = nil
        defaults.removeObject(forKey: Self.key)
    }
}
