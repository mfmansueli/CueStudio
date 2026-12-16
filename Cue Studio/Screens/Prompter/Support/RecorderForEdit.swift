//
//  RecorderForEdit.swift
//  Cue Studio
//

import Foundation

/// The recorder opened over the editor for one more clip (the timeline's "+" › Camera): what becomes of its take, and what the recorder
/// under the editor hears once this one is gone. Nil everywhere else: a take opens its review.
@MainActor
struct RecorderForEdit {
    /// The take, filed in Takes like any other: it goes into the edit instead of opening its review.
    let onTake: (Take) -> Void
    /// ✕, with nothing recorded.
    let onClose: () -> Void
    /// The camera, the Remote and the Apple Watch are let go: the recorder the editor opened from takes them back.
    let onGone: () -> Void
}
