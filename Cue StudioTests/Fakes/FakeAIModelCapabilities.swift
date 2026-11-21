//
//  FakeAIModelCapabilities.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// What the Apple Intelligence models can do, as a fixed list: the device model's state and the
/// languages (by ISO code) each one writes. Private Cloud Compute is off unless `cloud` is set.
///
/// A list of full identifiers ("pt-BR", "en-GB"), when set, is the answer for its model instead of the ISO codes: a variant one
/// model writes and the other doesn't (pt-PT on Private Cloud Compute only) can then be told apart from its base language.
nonisolated struct FakeAIModelCapabilities: AIModelCapabilities {
    var device: AIModelStatus = .available
    var deviceLanguages: Set<String> = ["en", "pt", "es", "fr", "de", "it", "ja", "ko", "zh", "tr", "vi", "nl", "sv", "da", "nb", "no"]
    var cloud: AIModelStatus?
    var cloudLanguages: Set<String> = []
    /// The device model's locales by full identifier (BCP 47), checked first: when set, `deviceLanguages` isn't read.
    var deviceLocales: Set<String>?
    /// Private Cloud Compute's locales by full identifier (BCP 47), checked first: when set, `cloudLanguages` isn't read.
    var cloudLocales: Set<String>?
    /// Private Cloud Compute's lookup can't tell (offline, timed out): every answer is `unknown`.
    var cloudUnknown = false

    var deviceStatus: AIModelStatus { device }
    var cloudStatus: AIModelStatus? { cloud }

    func deviceSupports(_ locale: Locale) -> Bool {
        if let deviceLocales { return deviceLocales.contains(locale.identifier(.bcp47)) }
        return deviceLanguages.contains(locale.language.languageCode?.identifier ?? "")
    }

    func cloudSupports(_ locale: Locale) async -> AILocaleSupport {
        if cloudUnknown { return .unknown }
        if let cloudLocales { return cloudLocales.contains(locale.identifier(.bcp47)) ? .supported : .unsupported }
        return cloudLanguages.contains(locale.language.languageCode?.identifier ?? "") ? .supported : .unsupported
    }
}
