//
//  SiriLanguageReading.swift
//  Cue Studio
//

import Foundation

/// The language Siri speaks on this iPhone. Apple Intelligence runs only when Siri and the iPhone use the same language (Settings › Apple
/// Intelligence & Siri), and FoundationModels doesn't say so: it answers that the model isn't ready, so Cue would ask for minutes that
/// never end. Behind a protocol so the rule is tested without the system's answer.
nonisolated protocol SiriLanguageReading: Sendable {
    /// Siri's language code ("en-US"); nil when the system gives none.
    var siriLanguage: String? { get }
}
