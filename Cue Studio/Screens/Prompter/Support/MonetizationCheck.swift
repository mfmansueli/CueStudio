//
//  MonetizationCheck.swift
//  Cue Studio
//

import Foundation

/// Warns before a take stops short of the platform's monetization minimum, and once the video runs past the network's maximum (Shorts
/// 3:00), every part of it summed.
nonisolated enum MonetizationCheck {
    /// Seconds still missing, or nil when there is no minimum or it was reached.
    static func secondsMissing(elapsed: TimeInterval, preset: PlatformPreset?) -> TimeInterval? {
        guard let minimum = preset?.minimum, elapsed < minimum else { return nil }
        return minimum - elapsed
    }

    /// Chip next to the recording clock: "18s to 1:00" or "Length goal met · 1:00". Only the length is known: never "monetizable" (the
    /// platform's other rules, and a cut in the editor, decide that; decision 8, 30/10/2026).
    /// Past the network's maximum it says that instead, a warning: the take goes on (owner, decision I, 18/12/2026).
    static func chipLabel(elapsed: TimeInterval, preset: PlatformPreset?) -> String? {
        if let maximum = pastMaximum(elapsed: elapsed, preset: preset) {
            return String(localized: "Past the \(DurationText.clock(maximum)) maximum")
        }
        guard let minimum = preset?.minimum else { return nil }
        if let missing = secondsMissing(elapsed: elapsed, preset: preset) {
            return String(localized: "\(DurationText.remaining(missing)) to \(DurationText.clock(minimum))")
        }
        return String(localized: "Length goal met · \(DurationText.clock(minimum))")
    }

    /// The network's maximum when the video is longer than it.
    static func pastMaximum(elapsed: TimeInterval, preset: PlatformPreset?) -> TimeInterval? {
        guard let maximum = preset?.maximum, elapsed > maximum else { return nil }
        return maximum
    }

    /// "18s short of 1:00"
    static func warningTitle(elapsed: TimeInterval, preset: PlatformPreset?) -> String? {
        guard let minimum = preset?.minimum, let missing = secondsMissing(elapsed: elapsed, preset: preset) else { return nil }
        return String(localized: "\(DurationText.remaining(max(1, missing))) short of \(DurationText.clock(minimum))")
    }
}
