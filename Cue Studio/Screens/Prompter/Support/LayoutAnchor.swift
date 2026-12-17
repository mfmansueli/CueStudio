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
    /// How far, in points, the text may be from its word before it is put back: less than this is the same place.
    static let tolerance: Double = 0.5
    /// How many times one placing may move the text back to its word. A script's first layout moves it a few times (once a paragraph before
    /// the word, at most); layouts that keep answering each other would move it forever, so past this the word is let go.
    static let seekBudget = 64

    let words: ScriptWords
    let word: Int
    /// On the prompter's clock: until then nothing scrolls the text.
    var holdsUntil: TimeInterval?
    /// How many times it moved the text back (`seekBudget`).
    var seeks = 0

    var place: ScriptPlace { words.place(ofWord: word) }
}
