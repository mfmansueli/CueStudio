//
//  ClipInsertion.swift
//  Cue Studio
//

import Foundation

/// Another recording ready to go into the edit as a clip (`TakeEdit.insertClips`): its file is already among the edit's media.
nonisolated struct ClipInsertion: Equatable, Sendable {
    var source: ClipSource
    /// The part of the recording that plays; nil: the whole of it.
    var part: TimeSpan?
    /// What the recording plays over.
    var background = BackgroundEffect()
    /// The clip it goes before, counted in the edit as it is before anything goes in; the number of clips, or more: the end.
    var index = Int.max
}
