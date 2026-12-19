//
//  PausedSpeechHint.swift
//  Cue Studio
//

import Foundation

/// When the recording card says the text is paused (owner, 17/12/2026): only once the creator has been speaking for a moment while a take
/// records and the text waits (not at once, not in silence), and until the text plays again. Pure, fed with each level the gate hears.
nonisolated struct PausedSpeechHint: Equatable, Sendable {
    /// Seconds of voice (the gate's, its short gaps between words included) before the card asks for ▶.
    static let after: TimeInterval = 1

    private(set) var isShown = false
    private var speakingSince: TimeInterval?

    /// `applies`: a take records and the text waits (not at the script's end).
    mutating func hear(speaking: Bool, at time: TimeInterval, applies: Bool) {
        guard applies else {
            speakingSince = nil
            isShown = false
            return
        }
        guard speaking else {
            speakingSince = nil
            return
        }
        let since = speakingSince ?? time
        speakingSince = since
        if time - since >= Self.after { isShown = true }
    }
}
