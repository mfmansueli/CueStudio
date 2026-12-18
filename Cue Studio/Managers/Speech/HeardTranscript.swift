//
//  HeardTranscript.swift
//  Cue Studio
//

import Foundation

/// The running transcript Voice Following reads: the finalized text plus the words still being recognized.
///
/// When the text is put somewhere else (⤒ Back to the top, a finger), what was heard is discarded, and so is anything the
/// recognizer reports late about the audio from before that moment. The recognizer finalizes words up to a second after they
/// were said, so a result carrying the end of the paragraph just read used to arrive after the jump; the tracker, now at the top
/// and seeing that paragraph ahead of it, ran the text back to where the creator had stopped (measured on an iPhone 15 Pro,
/// 18/12/2026: every try in pt-BR and en-US, ⤒ and finger, `VoiceFollowingJumpBackDeviceTests`). Each piece of a result carries
/// when it was said on the recognizer's clock (the audio fed so far), and a piece said before the cut is left out.
nonisolated struct HeardTranscript: Sendable {
    /// A stretch of a result and when it was said, in seconds of audio fed to the recognizer (nil when the recognizer didn't say).
    struct Piece: Equatable, Sendable {
        let text: String
        let start: Double?
        let end: Double?
    }

    let use: SpeechUse
    private(set) var finalized = ""
    private var epoch = 0
    /// Audio said before this second belongs to the text's previous place.
    private var cutoff: Double = 0

    init(use: SpeechUse) {
        self.use = use
    }

    /// Takes one result and returns the transcript to hand on. `epoch` and `cutoff` are the latest discard's: a new epoch
    /// starts the transcript over, keeping only what was said from `cutoff` on.
    mutating func heard(_ pieces: [Piece], isFinal: Bool, epoch current: Int, cutoff newCutoff: Double) -> String {
        if current != epoch {
            epoch = current
            cutoff = newCutoff
            finalized = ""
        }
        let text = pieces.filter(isSaidAfterTheCut).map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return finalized }
        let joined = finalized.isEmpty ? text : finalized + use.separator(after: finalized, before: text) + text
        guard isFinal else { return joined }
        finalized = joined
        if let limit = use.transcriptLimit { finalized = String(finalized.suffix(limit)) }
        return finalized
    }

    /// A piece whose middle comes after the cut: a word said across the tap goes with the half most of it was said in.
    private func isSaidAfterTheCut(_ piece: Piece) -> Bool {
        guard cutoff > 0, let start = piece.start else { return true }
        let end = max(start, piece.end ?? start)
        return (start + end) / 2 >= cutoff
    }
}
