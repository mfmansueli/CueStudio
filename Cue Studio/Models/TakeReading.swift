//
//  TakeReading.swift
//  Cue Studio
//

import Foundation

/// What a take read of its script (`Take.scriptReference`, the text as it was): from where to where. The places are kept as they were, not
/// moved to a sentence's start, so the rule that uses them (`TakeParts`) can change without touching saved takes.
nonisolated struct TakeReading: Codable, Hashable, Sendable {
    /// The word on the reading line when the recording started.
    var start: ScriptPlace
    /// The next word to read when it stopped. The same as `start` when the text never moved.
    var end: ScriptPlace
    /// Whether `end` is the word after the last one heard (Voice Following); else it is where the text had scrolled to, which says
    /// nothing about what was read.
    var followedVoice: Bool
    /// Stretches the creator jumped over inside the take, dragging the text forward: not read, so the video still needs them (gaps
    /// `TakeParts` asks for). Nil for a take that read on without jumping, and for every take from before.
    var skipped: [Skip]?
    /// Recorded from the editor ("+" › Camera) as one more clip of the video being edited: it stays a clip of that edit and a try of what it
    /// reads, never the passage that takes a whole take apart (`TakeParts`). Nil for every other take.
    var isForEdit: Bool?

    /// From the first word not read (where the take had got to) to the one it read on from after the jump.
    struct Skip: Codable, Hashable, Sendable {
        var from: ScriptPlace
        var to: ScriptPlace
    }
}
