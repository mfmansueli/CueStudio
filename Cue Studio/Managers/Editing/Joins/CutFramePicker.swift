//
//  CutFramePicker.swift
//  Cue Studio
//

import Foundation

/// Where inside a pause a join cuts: the last frame kept before it (the end of A) and the first after it (the start of B) chosen
/// so the face is most alike on both sides and the eyes are open, instead of cutting at fixed points. Candidates without a face
/// aren't picked while any has one.
nonisolated enum CutFramePicker {
    struct Candidate: Equatable, Sendable {
        var time: TimeInterval
        var face: JoinFace?
    }

    struct Choice: Hashable, Sendable {
        var end: Int
        var start: Int
        var score: Double
    }

    /// Eyes this much below the take's usual openness count as a blink.
    static let blinkFraction = 0.6
    /// What a blink on one side adds to the score (in face-distance units): more than any small move.
    static let blinkCost = 1.0

    /// Whether `face` blinks against `usualEyes` (the take's median openness).
    static func blinks(_ face: JoinFace, usualEyes: Double) -> Bool {
        face.eyes < usualEyes * blinkFraction
    }

    /// How much of the pause a join keeps (both sides together, seconds): never the whole pause, never none of it.
    static let kept: ClosedRange<TimeInterval> = 0.1...0.35

    /// The pair of candidates (one from `ends`, one from `starts`) whose faces are most alike, both with open eyes, keeping
    /// `kept` of `pause` (the end of A after the pause starts, the start of B before it ends).
    static func pick(ends: [Candidate], starts: [Candidate], usualEyes: Double, pause: TimeSpan, kept: ClosedRange<TimeInterval> = kept) -> Choice? {
        var best: Choice?
        for (endIndex, end) in ends.enumerated() {
            for (startIndex, start) in starts.enumerated() {
                let keeps = (end.time - pause.start) + (pause.end - start.time)
                guard kept.contains(keeps), end.time < start.time, let a = end.face, let b = start.face else { continue }
                var score = a.distance(to: b)
                if blinks(a, usualEyes: usualEyes) { score += blinkCost }
                if blinks(b, usualEyes: usualEyes) { score += blinkCost }
                if score < (best?.score ?? .infinity) {
                    best = Choice(end: endIndex, start: startIndex, score: score)
                }
            }
        }
        return best
    }

    /// The take's usual eye openness: the median of the faces seen.
    static func usualEyes(_ faces: [JoinFace]) -> Double {
        let sorted = faces.map(\.eyes).sorted()
        return sorted.isEmpty ? 0.3 : sorted[sorted.count / 2]
    }
}
