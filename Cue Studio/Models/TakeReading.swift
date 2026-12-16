//
//  TakeReading.swift
//  Cue Studio
//

import Foundation

/// What a take read of its script (`Take.scriptReference`, the text as it was): from where to where. The places are kept as they were, not
/// moved to a sentence's start, so the rule that uses them (`TakeContinuation`) can change without touching saved takes.
nonisolated struct TakeReading: Codable, Hashable, Sendable {
    /// The word on the reading line when the recording started.
    var start: ScriptPlace
    /// The next word to read when it stopped. The same as `start` when the text never moved.
    var end: ScriptPlace
    /// Whether `end` is the word after the last one heard (Voice Following); else it is where the text had scrolled to, which says
    /// nothing about what was read.
    var followedVoice: Bool
    /// The creator started the script over: a take from the top with nothing to go on from, or after "Back to the top". The takes before it
    /// no longer say where the next one starts. Nothing else on a take tells it from a Retake of the first part.
    var startsOver: Bool
}
