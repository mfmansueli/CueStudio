//
//  CaptionListen.swift
//  Cue Studio
//

import Foundation

/// How captions are asked for: with the words already heard where they fit, or by listening again, and in a language just picked,
/// which only counts once the creator agrees to replace the lines they corrected.
struct CaptionListen: Equatable {
    /// The language picked with it (its value nil: Automatic); nil when none was picked.
    var picking: CueLanguage??
    /// Listens again even where a transcript would do: what was heard before is what's wrong, or incomplete.
    var isAnew = false
}
