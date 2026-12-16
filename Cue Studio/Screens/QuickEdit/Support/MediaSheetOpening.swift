//
//  MediaSheetOpening.swift
//  Cue Studio
//

import Foundation

/// What "Add photo or video" opens on when the timeline's "+" was asked for something in particular.
nonisolated enum MediaSheetOpening: Hashable, Sendable {
    case photos
    case takes
    /// Already in hand (a video from Files): its part comes next.
    case picked(MediaPick)
}
