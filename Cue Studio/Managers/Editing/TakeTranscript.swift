//
//  TakeTranscript.swift
//  Cue Studio
//

import Foundation

/// What was said in a take, word by word with timings, and in which language ("en", "pt"…).
nonisolated struct TakeTranscript: Hashable, Sendable {
    var words: [TimedWord]
    /// The language heard, as `CaptionTranscriber.transcriptCode(for:code:)` keeps it: "pt", "zh-Hant", "pt-PT".
    var languageCode: String
    /// Languages the script uses for a stretch of its own ("en" in a Portuguese script) that this take
    /// couldn't be heard in (no model for it here, or listening failed), so those stretches may be
    /// missing from the words. Empty when every language the script uses was heard.
    var unheardLanguages: [String] = []

    /// The language alone ("pt" for a take heard in pt-PT, "zh" for zh-Hant), as the tables of hesitations and restarts
    /// (`FillerWordDetector`, `RetakeDetector`) and Clean up's hearing know it.
    var spokenLanguage: String {
        Locale.Language(identifier: languageCode).languageCode?.identifier ?? languageCode
    }
}
