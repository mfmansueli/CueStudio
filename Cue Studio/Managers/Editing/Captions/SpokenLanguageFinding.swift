//
//  SpokenLanguageFinding.swift
//  Cue Studio
//

import Foundation

/// What hearing a take's first seconds in its likely languages said about the one spoken (`SpokenLanguageIdentifier`).
nonisolated enum SpokenLanguageFinding: Equatable, Sendable {
    case spoken(CueLanguage)
    /// Too little was heard to tell (music, a few words), or nothing here can judge it: the language it would be heard in stays.
    case unsure
    /// People talk, and none of the languages tried understood them. Captions in any of them would be nonsense, so the creator is
    /// asked which language it is.
    case notUnderstood
}
