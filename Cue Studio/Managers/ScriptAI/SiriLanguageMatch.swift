//
//  SiriLanguageMatch.swift
//  Cue Studio
//

import Foundation

/// Whether Siri speaks another language than the iPhone, the one setting that keeps Apple Intelligence from running while FoundationModels
/// reports a model not ready (or Apple Intelligence off). Pure.
nonisolated enum SiriLanguageMatch {
    /// True only when both are known and their languages differ ("en-US" and "pt-BR"). A region apart ("en-GB" and "en-US") or a script
    /// ("zh-Hans" and "zh-CN") isn't told: sending the creator to a setting that may not be the cause would be worse than the plain wait.
    static func differs(siri: String?, iPhone: String?) -> Bool {
        guard let siri = code(siri), let iPhone = code(iPhone) else { return false }
        return siri != iPhone
    }

    private static func code(_ identifier: String?) -> String? {
        guard let identifier, !identifier.isEmpty else { return nil }
        return Locale.Language(identifier: identifier).languageCode?.identifier
    }
}
