//
//  LayoutAnchor.swift
//  Cue Studio
//

import Foundation

/// The word the text was put at, kept on the reading guide whatever its layout does (its first measures, another font, another width, the
/// recording box that narrows) until the text moves: by itself, under a finger, or back to the top.
nonisolated struct LayoutAnchor: Sendable {
    /// How long, in seconds, the box takes to narrow as a take starts (`ReadingLayout`, 0.3 s), with a little to spare: the text waits for
    /// it, or it would scroll from a place the new lines have moved.
    static let boxNarrowing: TimeInterval = 0.35

    let words: ScriptWords
    let word: Int
    /// On the prompter's clock: until then nothing scrolls the text.
    var holdsUntil: TimeInterval?

    var place: ScriptPlace { words.place(ofWord: word) }
}
