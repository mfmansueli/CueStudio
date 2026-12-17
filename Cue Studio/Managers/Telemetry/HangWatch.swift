//
//  HangWatch.swift
//  Cue Studio
//

import Foundation

/// When the main thread stopped answering, from its last heartbeat (`PrompterHangWatchdog`): one report as a freeze passes `threshold`, never
/// another until the heartbeat is back. Pure, so the rule is tested without threads or a clock.
nonisolated struct HangWatch: Sendable {
    /// What a check found.
    enum Finding: Equatable, Sendable {
        /// The main thread has been silent this long, the first time past the threshold.
        case froze(seconds: Double)
    }

    /// Silent this long is a freeze a creator sees (Apple counts a hang from 250 ms; a frozen teleprompter is a lot longer).
    static let threshold: TimeInterval = 2

    private(set) var lastBeat: TimeInterval?
    private(set) var reportedSince: TimeInterval?

    /// The main thread answered at `time`.
    mutating func beat(at time: TimeInterval) {
        lastBeat = time
        reportedSince = nil
    }

    /// Paused (Cue left the screen, the recorder closed): what comes before the next beat counts nothing.
    mutating func pause() {
        lastBeat = nil
        reportedSince = nil
    }

    /// Asked from another thread at `time`.
    mutating func check(at time: TimeInterval) -> Finding? {
        guard let lastBeat, reportedSince == nil else { return nil }
        let silent = time - lastBeat
        guard silent >= Self.threshold else { return nil }
        reportedSince = lastBeat
        return .froze(seconds: silent)
    }
}
