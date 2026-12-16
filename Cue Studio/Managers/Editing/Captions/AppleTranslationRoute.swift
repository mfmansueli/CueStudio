//
//  AppleTranslationRoute.swift
//  Cue Studio
//

import Foundation
import Translation

/// How Apple's translation is asked for: the way iOS prefers on this device. An iPhone with Apple Intelligence translates with it and
/// has every language at once; any other iPhone downloads each language the first time (iOS asks). Debug builds take that second way
/// on any iPhone with `-uiTestTranslationDownloads`, to see the download on one that wouldn't need it (measured on an iPhone 15 Pro,
/// 16/12/2026: every language "installed" with only English downloaded).
nonisolated enum AppleTranslationRoute {
    static var availability: LanguageAvailability {
        needsDownloads ? LanguageAvailability(preferredStrategy: .lowLatency) : LanguageAvailability()
    }

    static func configuration(from source: Locale.Language?, to target: Locale.Language) -> TranslationSession.Configuration {
        needsDownloads
            ? TranslationSession.Configuration(source: source, target: target, preferredStrategy: .lowLatency)
            : TranslationSession.Configuration(source: source, target: target)
    }

    private static var needsDownloads: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uiTestTranslationDownloads")
        #else
        false
        #endif
    }
}
