//
//  PlacedText.swift
//  Cue Studio
//

import Foundation

/// Why the recorder's text waits inside the script instead of at its top: Cue put it there. Said over the controls (`ContinuationLine`) until
/// the text moves.
nonisolated enum PlacedText: Equatable, Sendable {
    /// Goes on from where the takes stopped, after this one.
    case after(take: Int)
    /// A Retake of this one, from where it started.
    case retake(take: Int)
}
