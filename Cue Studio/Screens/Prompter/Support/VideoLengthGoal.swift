//
//  VideoLengthGoal.swift
//  Cue Studio
//

import Foundation

/// A network's length goal (TikTok's 1:00) is the video's, not a take's: a video recorded in parts counts the parts that play before the
/// take being recorded.
nonisolated enum VideoLengthGoal {
    /// Seconds of the parts that start before `word` (their first word, and how long they last): the take goes on after them, and the ones
    /// from `word` on are what it records again.
    static func secondsBefore(_ word: Int, parts: [(start: Int, seconds: TimeInterval)]) -> TimeInterval {
        parts.filter { $0.start + ScriptSentences.imprecision < word }.reduce(0) { $0 + $1.seconds }
    }
}
