//
//  SpokenLanguageListening.swift
//  Cue Studio
//

import Foundation

/// Hears a short stretch of a take in one language and says how well it understood it (`SpokenLanguageIdentifier`).
nonisolated protocol SpokenLanguageListening: Sendable {
    /// The recognizer that hears `language` on this device; nil when none does.
    func engine(for language: CueLanguage) async -> SpeechEngine?
    /// Nil when this device can't judge the language: no recognizer, one that doesn't rate its words, or (unless `mayDownload`) a
    /// model that isn't on the device yet. Reports a download through `progress`. Throws `CancellationError` when cancelled.
    func score(
        of clip: URL, in language: CueLanguage, mayDownload: Bool, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageScore?
}
