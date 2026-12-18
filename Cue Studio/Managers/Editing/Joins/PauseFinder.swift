//
//  PauseFinder.swift
//  Cue Studio
//

import Foundation

/// The pauses inside a recording, from its loudness over time: where a join can cut. A pause is a quiet stretch between two
/// stretches of speech (never the silence before the first word or after the last), at least `shortest` long. Quiet is
/// measured against the recording's own floor, so a noisy room and a silent one both find their pauses.
nonisolated enum PauseFinder {
    /// How often the loudness is read.
    static let interval: TimeInterval = 0.02
    /// Pauses shorter than this are breaths between words, not a place to cut.
    static let shortest: TimeInterval = 0.35
    /// A louder blip shorter than this inside a pause (a click, a lip smack) doesn't end it.
    static let blip: TimeInterval = 0.06

    /// The room's floor (dBFS): the 10th percentile of the levels.
    static func floor(of levels: [Float]) -> Float {
        guard !levels.isEmpty else { return -90 }
        let sorted = levels.map { max($0, -90) }.sorted()
        return sorted[Int(Double(sorted.count - 1) * 0.1)]
    }

    /// Louder than this (dBFS) is speech: 10 dB over the floor, never above the median's 6 dB below.
    static func threshold(of levels: [Float]) -> Float {
        guard !levels.isEmpty else { return -40 }
        let sorted = levels.map { max($0, -90) }.sorted()
        let median = sorted[sorted.count / 2]
        return min(floor(of: levels) + 10, median - 6)
    }

    /// The pauses in `levels` (dBFS, one every `interval` seconds), in seconds of the recording.
    static func pauses(levels: [Float], interval: TimeInterval = interval, shortest: TimeInterval = shortest) -> [TimeSpan] {
        guard levels.count > 2, interval > 0 else { return [] }
        let limit = threshold(of: levels)
        var loud = levels.map { $0 >= limit }
        // A blip too short to be speech is part of the quiet around it.
        let blipCount = max(1, Int((blip / interval).rounded()))
        var index = 0
        while index < loud.count {
            guard loud[index] else { index += 1; continue }
            var end = index
            while end < loud.count, loud[end] { end += 1 }
            if end - index <= blipCount, index > 0, end < loud.count {
                for position in index..<end { loud[position] = false }
            }
            index = end
        }
        var result: [TimeSpan] = []
        var quietStart: Int?
        var heardSpeech = false
        for (position, isLoud) in loud.enumerated() {
            if isLoud {
                if let start = quietStart, heardSpeech, Double(position - start) * interval >= shortest {
                    result.append(TimeSpan(start: Double(start) * interval, end: Double(position) * interval))
                }
                quietStart = nil
                heardSpeech = true
            } else if quietStart == nil {
                quietStart = position
            }
        }
        return result
    }
}
