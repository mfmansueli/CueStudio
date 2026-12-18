//
//  ScriptEndCountdown.swift
//  Cue Studio
//

import Foundation

/// "Stop when script ends" (owner, 18/12/2026): the take stops on its own only after the creator has finished. The countdown starts once
/// the text has reached its end (with Voice, the last word heard) and the creator is quiet; it runs `seconds`, said on the recording card
/// ("Script finished · stopping in 5 · tap to keep recording"). Speaking again holds it (an improvised ending, a last thought), and the next
/// silence starts it over from the top. A tap keeps the take recording: no countdown again for it. Pure, fed with the voice gate's levels
/// and a clock, so every case is tested without a microphone (`ScriptEndCountdownTests`).
nonisolated struct ScriptEndCountdown: Equatable, Sendable {
    /// Seconds from the last silence to the stop.
    static let seconds: TimeInterval = 5

    enum Phase: Equatable, Sendable {
        /// The text hasn't ended, or the setting is off: nothing to count.
        case idle
        /// The text ended while the creator still speaks: it waits for them to stop.
        case waitingForSilence
        /// Quiet since this time: the take stops `seconds` later.
        case counting(since: TimeInterval)
        /// Tapped: this take records until Stop.
        case kept
    }

    private(set) var phase: Phase = .idle

    /// The text reached its end while a take records with the setting on. `speaking`: the voice gate hears the creator right now.
    mutating func textEnded(speaking: Bool, at time: TimeInterval) {
        guard phase == .idle else { return }
        phase = speaking ? .waitingForSilence : .counting(since: time)
    }

    /// Each level the gate hears. Speaking holds the countdown; going quiet starts it over.
    mutating func hear(speaking: Bool, at time: TimeInterval) {
        switch phase {
        case .waitingForSilence where !speaking:
            phase = .counting(since: time)
        case .counting where speaking:
            phase = .waitingForSilence
        default:
            break
        }
    }

    /// A tap on the line or the screen: the take goes on, and nothing counts again for it.
    mutating func keepRecording() {
        guard phase != .idle else { return }
        phase = .kept
    }

    /// The text left its end (⤒, a finger), the take stopped, or a new one started: nothing counts.
    mutating func reset() {
        phase = .idle
    }

    /// Whole seconds left, as the card says them (5, 4, … 1); nil while nothing counts.
    func remaining(at time: TimeInterval) -> Int? {
        guard case .counting(let since) = phase else { return nil }
        return max(1, Int((Self.seconds - (time - since)).rounded(.up)))
    }

    /// The countdown ran out: the take stops.
    func isDone(at time: TimeInterval) -> Bool {
        guard case .counting(let since) = phase else { return false }
        return time - since >= Self.seconds
    }

    /// The card shows the line while it counts; while the creator speaks the take simply goes on.
    var isShown: Bool {
        if case .counting = phase { return true }
        return false
    }
}
