//
//  ScriptPlace.swift
//  Cue Studio
//

import Foundation

/// A place in a script's spoken text: a paragraph (the ones the prompter shows, `CueParser.paragraphs`) and a character in it, its cues
/// left out. It means the same at any font, size, width or speed, and in any recognizer's language, which scroll offsets and word numbers
/// don't; in an edited script, `ScriptPlaceFinder` finds it again.
nonisolated struct ScriptPlace: Codable, Hashable, Sendable {
    var paragraph: Int
    var character: Int

    static let top = ScriptPlace(paragraph: 0, character: 0)
}
