//
//  PlacedText.swift
//  Cue Studio
//

import Foundation

/// Why the recorder's text waits inside the script instead of at its top: Cue put it there. Said over the controls (`ContinuationLine`) until
/// the text moves. Never a take's number (the owner, 17/12/2026): what the creator does is the part, not the file.
nonisolated enum PlacedText: Equatable, Sendable {
    /// Goes on from where the takes stopped.
    case continues
    /// Goes back to words the creator left out earlier, not to where the last take stopped (`TakeParts.nextFillsAGap`).
    case missingPart
    /// A Retake of the take reviewed, from where it started.
    case retake
}
