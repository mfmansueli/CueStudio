//
//  PartsOpening.swift
//  Cue Studio
//

import Foundation

/// A video recorded in parts as the editor opens it the first time ("Before you edit"): the take that plays for each part, in the
/// script's order, and whether long pauses are cut. The editor is opened on the first one, which keeps the edit.
nonisolated struct PartsOpening: Equatable, Sendable {
    /// One per part that goes in, in order; never empty.
    var takes: [Take]
    /// Every take the creator was shown, put in or not: none comes in by itself later (`TakeEdit.partsSeen`).
    var seen: [UUID]
    /// Cut long pauses: Clean up's pauses heard clearly, cut with a natural breath left, as one undo step once the editor is open.
    var cutsLongPauses: Bool
    /// For each of `takes`, the words it plays when it is a piece of a take that went over a stretch without saying it
    /// (`TakeParts.Part.spoken`: words of the text the take read, its `scriptReference`; `PartPieceTimes`); nil, or none at all, plays
    /// the take whole.
    var pieces: [Range<Int>?] = []

    /// The words `takes[index]` plays, when it is a piece.
    func piece(at index: Int) -> Range<Int>? {
        pieces.indices.contains(index) ? pieces[index] : nil
    }
}
