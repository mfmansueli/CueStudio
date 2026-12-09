//
//  AppLinks.swift
//  Cue Studio
//

import Foundation

/// External links shown in the app.
nonisolated enum AppLinks {
    /// Cue uses Apple's standard license agreement.
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    /// Cue's privacy policy on Appolium Labs' site (its source: `AppoliumLabs/site/src/cue/privacy.html`), required for
    /// subscriptions on the App Store: Settings › About, Settings › Privacy & AI data, the paywall's small print and Ultra AI's
    /// permission open it, in the language the app is showing (the site has the policy in all of the app's languages).
    static var privacyPolicy: URL? { privacyPolicy(localization: Bundle.main.preferredLocalizations.first ?? "en") }

    /// The policy's page for one of the app's localizations: English (and en-GB) at `/cue/privacy`, the others at
    /// `/<the site's folder>/cue-privacy`; one the site doesn't have opens the English page.
    static func privacyPolicy(localization: String) -> URL? {
        guard let folder = privacyPolicyFolders[localization] else { return URL(string: "https://appoliumlabs.web.app/cue/privacy") }
        return URL(string: "https://appoliumlabs.web.app/\(folder)/cue-privacy")
    }

    /// The site's folder for each of the app's localizations (Brazilian Portuguese is the catalog's `pt`, Latin American Spanish its
    /// `es-419`, served by the site's Mexican page).
    private static let privacyPolicyFolders: [String: String] = [
        "ar": "ar", "da": "da", "de": "de", "es": "es", "es-419": "es-mx", "fr": "fr", "fr-CA": "fr-ca", "hi": "hi", "id": "id",
        "it": "it", "ja": "ja", "ko": "ko", "nb": "nb", "nl": "nl", "pt": "pt-br", "pt-PT": "pt-pt", "sv": "sv", "th": "th",
        "tr": "tr", "vi": "vi", "zh-Hans": "zh-hans", "zh-Hant": "zh-hant",
    ]
    /// Newer copies of `PlatformRules.json` (a static file, e.g. on GitHub Pages). While nil, the
    /// app uses the rules it shipped with.
    static let platformRules: URL? = nil
    /// How Anthropic treats what Ultra AI sends (no training on API data, deleted within 30 days, or kept up to 2 years when its safety systems
    /// flag a request as breaking its usage policy): Settings › Privacy & AI data › What Ultra AI sends.
    static let anthropicCommercialTerms = URL(string: "https://www.anthropic.com/legal/commercial-terms")
}
