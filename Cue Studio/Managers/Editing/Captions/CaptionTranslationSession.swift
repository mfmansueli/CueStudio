//
//  CaptionTranslationSession.swift
//  Cue Studio
//

import Foundation

/// Translates sentences from one language to another, on the device.
protocol CaptionTranslationSession {
    /// Downloads the languages when they aren't on the iPhone (the system asks first). Throws when that is closed or fails.
    func prepare() async throws
    /// `texts` translated, in the same order. Throws when the translation fails or is cancelled.
    func translate(_ texts: [String]) async throws -> [String]
}
