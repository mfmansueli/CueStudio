//
//  VoicedStretches.swift
//  Cue Studio
//

import Foundation

/// When a voice was heard in the audio fed to the recognizer, on the recognizer's own clock (seconds fed), so a result that runs
/// across a jump can be split where the voice was rather than by its timing alone (`HeardTranscript`).
///
/// The recognizers time the words still being said as one piece from where they think the sentence began, which can be seconds of
/// quiet before the jump (pt-BR on the iPhone 18 Pro Max, 19/12/2026, device-000081600014398611100036-20261219-084454: Selfie ⇄
/// Studio, a piece timed from 3.7 s before the cut, "O design" said after it counted as before, and the text found the voice 3 s
/// late). A buffer is a voice when it is louder than the room by a margin and than a floor no voice near the phone is under.
nonisolated struct VoicedStretches: Equatable, Sendable {
    /// Stretches of voice, oldest first.
    private(set) var stretches: [ClosedRange<Double>] = []
    /// The room's level: follows quiet at once, rises slowly with steady noise (a voice pauses often enough to bring it back).
    private(set) var room: Float?

    /// A level (RMS of full scale) under this is never a voice near the phone: about −44 dBFS.
    static let quietest: Float = 0.006
    /// A voice is at least this many times the room's level (about 10 dB).
    static let aboveTheRoom: Float = 3
    /// How much of the gap to a louder level the room's level closes per second.
    static let roomRise: Float = 0.05
    /// Gaps shorter than this between loud buffers are the same stretch.
    static let join = 0.05
    /// How long back stretches are kept.
    static let kept = 60.0

    /// One buffer of audio, from `start` to `end` on the recognizer's clock, at `level`.
    mutating func hear(level: Float, from start: Double, to end: Double) {
        let isVoice = level >= max(Self.quietest, (room ?? 0) * Self.aboveTheRoom)
        if let room, level >= room {
            self.room = room + (level - room) * min(1, Self.roomRise * Float(max(0, end - start)))
        } else {
            room = level
        }
        guard isVoice, end > start else { return prune(before: end - Self.kept) }
        if let last = stretches.last, start - last.upperBound <= Self.join {
            stretches[stretches.count - 1] = last.lowerBound...max(last.upperBound, end)
        } else {
            stretches.append(start...end)
        }
        prune(before: end - Self.kept)
    }

    /// Seconds of voice between `start` and `end`.
    func voiced(from start: Double, to end: Double) -> Double {
        guard end > start else { return 0 }
        return stretches.reduce(0) { total, stretch in
            total + max(0, min(end, stretch.upperBound) - max(start, stretch.lowerBound))
        }
    }

    private mutating func prune(before time: Double) {
        stretches.removeAll { $0.upperBound < time }
    }
}
