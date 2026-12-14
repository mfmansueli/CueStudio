//
//  SystemSiriLanguage.swift
//  Cue Studio
//

import Foundation
import Intents

/// Siri's language as the system tells it (`INPreferences.siriLanguageCode()`): no permission is asked, and nothing is sent anywhere.
nonisolated struct SystemSiriLanguage: SiriLanguageReading {
    var siriLanguage: String? {
        let code = INPreferences.siriLanguageCode()
        return code.isEmpty ? nil : code
    }
}
