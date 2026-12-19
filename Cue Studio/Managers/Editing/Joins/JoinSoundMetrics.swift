//
//  JoinSoundMetrics.swift
//  Cue Studio
//

import Foundation

/// How a join sounds, measured without listening: whether the level right before and right after it is the same (a step is a
/// room that changes), whether the sound falls into a hole there (the floor drops for a moment: the "breathing" of a cut), and whether
/// it clicks (a jump in the waveform far sharper than anything around it).
nonisolated enum JoinSoundMetrics {
    struct Report: Equatable, Sendable {
        /// dB between the floor before and after (0 the same room).
        var floorStep: Double
        /// dB the quietest 5 ms at the join falls under the level around it (0 or less: no hole).
        var hole: Double
        /// The sharpest jump at the join over the sharpest around it (under 2: no click).
        var click: Double
    }

    /// Loudness (dB) of `samples[from..<to]` in windows of `window` samples.
    static func levels(_ samples: [Float], from: Int, to: Int, window: Int) -> [Double] {
        stride(from: max(0, from), to: min(samples.count, to) - window + 1, by: window).map { start in
            var sum: Float = 0
            for index in start..<(start + window) { sum += samples[index] * samples[index] }
            return 10 * log10(Double(max(sum / Float(window), 1e-12)))
        }
    }

    /// The floor (20th percentile of 10 ms levels) of a stretch.
    static func floor(_ samples: [Float], from: Int, to: Int, rate: Double) -> Double {
        let values = levels(samples, from: from, to: to, window: max(1, Int(0.01 * rate))).sorted()
        return values.isEmpty ? -120 : values[Int(Double(values.count - 1) * 0.2)]
    }

    /// The report at `join` (a sample index), against the sound right around it (15–60 ms each side: the kept pause, the room).
    static func measure(_ samples: [Float], rate: Double, join: Int) -> Report {
        let window = max(1, Int(0.005 * rate))
        let near = Int(0.015 * rate), far = Int(0.06 * rate)
        func median(_ values: [Double]) -> Double { values.isEmpty ? -120 : values.sorted()[values.count / 2] }
        let before = median(levels(samples, from: join - far, to: join - near, window: window))
        let after = median(levels(samples, from: join + near, to: join + far, window: window))
        let quietest = levels(samples, from: join - near, to: join + near, window: window).min() ?? min(before, after)
        func jump(_ index: Int) -> Float {
            guard index >= 2, index < samples.count else { return 0 }
            return abs(samples[index] - 2 * samples[index - 1] + samples[index - 2])
        }
        let edge = Int(0.003 * rate)
        let atJoin = ((join - edge)...(join + edge)).map(jump).max() ?? 0
        var around = ((join - Int(0.3 * rate))..<(join - edge)).map(jump) + ((join + edge + 1)..<(join + Int(0.3 * rate))).map(jump)
        around.sort()
        let typical = around.isEmpty ? 0 : around[Int(Double(around.count - 1) * 0.999)]
        return Report(floorStep: abs(after - before), hole: min(before, after) - quietest, click: Double(atJoin / max(typical, 1e-9)))
    }
}
