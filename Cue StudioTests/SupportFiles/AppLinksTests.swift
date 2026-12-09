//
//  AppLinksTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The privacy policy opens in the language the app shows: the site has a page for each of the app's localizations.
struct AppLinksTests {
    @Test(arguments: [
        ("en", "https://appoliumlabs.web.app/cue/privacy"),
        ("en-GB", "https://appoliumlabs.web.app/cue/privacy"),
        ("pt", "https://appoliumlabs.web.app/pt-br/cue-privacy"),
        ("pt-PT", "https://appoliumlabs.web.app/pt-pt/cue-privacy"),
        ("es", "https://appoliumlabs.web.app/es/cue-privacy"),
        ("es-419", "https://appoliumlabs.web.app/es-mx/cue-privacy"),
        ("fr-CA", "https://appoliumlabs.web.app/fr-ca/cue-privacy"),
        ("nb", "https://appoliumlabs.web.app/nb/cue-privacy"),
        ("zh-Hant", "https://appoliumlabs.web.app/zh-hant/cue-privacy"),
        ("xx", "https://appoliumlabs.web.app/cue/privacy"),
    ])
    func privacyPolicyFollowsTheLocalization(localization: String, expected: String) {
        #expect(AppLinks.privacyPolicy(localization: localization)?.absoluteString == expected)
    }

    /// Every localization of the String Catalog has its page (none falls back to English but English itself).
    @Test func everyLocalizationHasItsOwnPage() throws {
        let localizations = Bundle.main.localizations.filter { $0 != "Base" && !$0.hasPrefix("en") }
        #expect(!localizations.isEmpty)
        for localization in localizations {
            let url = try #require(AppLinks.privacyPolicy(localization: localization))
            #expect(url.path() != "/cue/privacy", "\(localization) opens the English policy")
        }
    }
}
