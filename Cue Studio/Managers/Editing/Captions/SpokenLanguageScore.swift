//
//  SpokenLanguageScore.swift
//  Cue Studio
//

import Foundation

/// How well one language's recognizer understood a few seconds of a take: the mean of the confidence it gives each word, how
/// many words it heard, and the language what it wrote is in (a recognizer writes what it hears in the language it hears it in:
/// Spanish's wrote English for an English reading); nil when that can't be told.
nonisolated struct SpokenLanguageScore: Equatable, Sendable {
    var confidence: Double
    var words: Int
    var writtenIn: CueLanguage?
    /// Which recognizer heard it: the two rate words on scales of their own, so their scores are never compared with each other.
    var engine: SpeechEngine = .transcriber

    /// Wrote what it heard in `language` itself, or in letters that can't be read (Hindi's, in Latin ones). Writing says the
    /// language, never its region: European Portuguese written by pt-PT's recognizer reads as Portuguese, and is pt-PT's.
    func isWrittenIn(_ language: CueLanguage) -> Bool {
        writtenIn == nil || writtenIn?.base == language.base
    }
}
