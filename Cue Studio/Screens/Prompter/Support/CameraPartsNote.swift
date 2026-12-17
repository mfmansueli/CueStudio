//
//  CameraPartsNote.swift
//  Cue Studio
//

import Foundation

/// What the line over the controls says of a video being recorded in parts, back on the camera after a take (`ContinuationLine`). Parts by
/// their number in the script's order, never a take's number.
nonisolated enum CameraPartsNote: Equatable, Sendable {
    /// "Part 1 is in." The text waits where the next part starts.
    case partIn(Int)
    /// "Part 2 redone. The first try stays in Takes."
    case redone(Int)
    /// "All 3 parts are in." Nothing is left to record: Done · Edit video · 3 parts.
    case allIn(Int)

    /// The part it speaks of; nil once the video is whole.
    var part: Int? {
        switch self {
        case .partIn(let part), .redone(let part): part
        case .allIn: nil
        }
    }
}
