//
//  PrompterSpeechRig+Lateness.swift
//  Cue StudioTests
//

import Foundation

/// How late the text showed a reading, so a suite that waits long enough not to call a late text lost still says how late it was
/// (the old recognizer, dictation, can show a short reading 3 s after it was said; the owner decides if that matters).
extension PrompterSpeechRig {
    struct Lateness {
        /// Seconds from the end of each word said to the tracker passing it, for the words it passed.
        let seconds: [TimeInterval]
        /// Words said that the tracker never passed.
        let missed: Int

        var median: TimeInterval? { seconds.isEmpty ? nil : seconds.sorted()[seconds.count / 2] }
        var most: TimeInterval? { seconds.max() }

        var text: String {
            guard let median, let most else { return "late: no word shown" }
            return String(format: "late median %.1f s worst %.1f s", median, most) + (missed > 0 ? " (\(missed) words never)" : "")
        }
    }

    /// `ends[i]` is when word `first + i` ended; the tracker has passed it once it is at `first + i + 1` or beyond.
    static func lateness(_ moments: [Moment], first: Int, ends: [TimeInterval]) -> Lateness {
        var seconds: [TimeInterval] = []
        var missed = 0
        for (index, end) in ends.enumerated() {
            if let shown = moments.first(where: { $0.time >= end - 0.5 && $0.heard >= first + index + 1 }) {
                seconds.append(max(0, shown.time - end))
            } else {
                missed += 1
            }
        }
        return Lateness(seconds: seconds, missed: missed)
    }

    /// Where the tracker was `window` seconds after the last word: what a suite that stopped watching then would have seen.
    static func heard(_ moments: [Moment], within window: TimeInterval, after lastEnd: TimeInterval) -> Int {
        moments.last { $0.time <= lastEnd + window }?.heard ?? 0
    }
}
