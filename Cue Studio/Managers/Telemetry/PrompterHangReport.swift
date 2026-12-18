//
//  PrompterHangReport.swift
//  Cue Studio
//

import Foundation

/// The prompter froze on a creator's iPhone (the main thread silent past `HangWatch.threshold`), as a non-fatal report "Prompter.hang": what the
/// prompter was doing, never the script or anything the creator made. MetricKit says the same a day later without the screen
/// (`DiagnosticsObserver`); this one says it was the teleprompter, and in which state.
nonisolated struct PrompterHangReport: Hashable, Sendable {
    /// The prompter's state, as the main thread last saw it.
    struct State: Hashable, Sendable {
        var mode = "selfie"
        var scrollMode = "voice"
        var isPlaying = false
        var isRecording = false
        var isCountingDown = false
        /// Cue put the text inside the script (a take going on, a Retake).
        var isPlaced = false
    }

    let state: State
    let seconds: Double

    static let domain = "Prompter.hang"

    var keys: [String: Any] {
        [
            "seconds": Int(seconds.rounded()),
            "mode": state.mode,
            "scrollMode": state.scrollMode,
            "playing": state.isPlaying,
            "recording": state.isRecording,
            "countingDown": state.isCountingDown,
            "placed": state.isPlaced,
        ]
    }

    var line: String {
        "Prompter froze \(Int(seconds.rounded())) s · \(state.mode) · \(state.scrollMode) · playing \(state.isPlaying) · recording \(state.isRecording)"
            + " · countdown \(state.isCountingDown) · placed \(state.isPlaced)"
    }
}
