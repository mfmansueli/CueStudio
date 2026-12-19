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
///
/// The old recognizer (dictation: the iPad Pro of 2020 in every language, iPhones in nl, sv, da, nb, tr, id, ar, th, vi) reports the
/// words still being said as one piece timed from where the sentence began, so a piece can hold both sides of the cut. Only its
/// words after the cut are kept: as many leading words go as the piece had before the jump, or as its share of time before the cut
/// holds, whichever is more (measured on an iPad Pro, 18/12/2026: with the piece dropped whole, the text lost the voice after ⤒).
/// The share counts only the seconds a voice was heard (`VoicedStretches`) when there are any: a piece timed from seconds of quiet
/// before the cut holds no words from them.
nonisolated struct HeardTranscript: Sendable {
    /// A stretch of a result and when it was said, in seconds of audio fed to the recognizer (nil when the recognizer didn't say).
    struct Piece: Equatable, Sendable {
        let text: String
        let start: Double?
        let end: Double?
    }

    let use: SpeechUse
    /// Off, nothing is left out (to measure the cut against the old behaviour on a device: `VoiceFollowingJumpBackDeviceTests`).
    let cutsAtJumps: Bool
    private(set) var finalized = ""
    /// Pieces of the latest result left out as said before the cut.
    private(set) var lastDropped = 0
    private var epoch = 0
    /// Audio said before this second belongs to the text's previous place.
    private var cutoff: Double = 0
    /// How far past the cut a piece can end and still hold only words said before it.
    static let reportedLate = 0.75
    /// Words in each piece of the latest result, by when the piece began: this epoch's, and the one before the cut.
    private var latestUnits: [Double: Int] = [:]
    private var unitsBeforeTheCut: [Double: Int] = [:]
    /// When a voice was heard, as of the latest result (nil: not known, the share is by time).
    private var voice: VoicedStretches?

    init(use: SpeechUse, cutsAtJumps: Bool = true) {
        self.use = use
        self.cutsAtJumps = cutsAtJumps
    }

    /// Takes one result and returns the transcript to hand on. `epoch` and `cutoff` are the latest discard's: a new epoch
    /// starts the transcript over, keeping only what was said from `cutoff` on.
    mutating func heard(_ pieces: [Piece], isFinal: Bool, epoch current: Int, cutoff newCutoff: Double, voice: VoicedStretches? = nil) -> String {
        self.voice = voice
        if current != epoch {
            epoch = current
            cutoff = cutsAtJumps ? newCutoff : 0
            finalized = ""
            unitsBeforeTheCut = latestUnits
            latestUnits = [:]
        }
        for piece in pieces {
            guard let start = piece.start else { continue }
            let units = Self.units(of: piece.text).count
            latestUnits[start] = units
            // A piece still ending before the cut, or just after it, after the jump: more of what was said before it. A piece of the
            // words still being said ends where the recognizer has listened to, up to 0.6 s past its last word (a person reading
            // en-US on the iPhone 15 Pro, 18/12/2026): what it adds that soon after the cut was said before the tap.
            if cutoff > 0, start < cutoff, let end = piece.end, end <= cutoff + Self.reportedLate {
                unitsBeforeTheCut[start] = max(unitsBeforeTheCut[start] ?? 0, units)
            }
        }
        let kept = pieces.compactMap(partSaidAfterTheCut)
        lastDropped = pieces.count - kept.count
        let text = kept.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return finalized }
        let joined = finalized.isEmpty ? text : finalized + use.separator(after: finalized, before: text) + text
        guard isFinal else { return joined }
        finalized = joined
        if let limit = use.transcriptLimit { finalized = String(finalized.suffix(limit)) }
        return finalized
    }

    /// What of a piece was said after the cut, or nil when none of it was. A word said across the tap goes with the half most of it
    /// was said in; a piece of several words across the cut keeps its words after it.
    private func partSaidAfterTheCut(_ piece: Piece) -> String? {
        guard cutoff > 0, let start = piece.start else { return piece.text }
        let end = max(start, piece.end ?? start)
        if start >= cutoff { return piece.text }
        if end <= cutoff { return nil }
        let units = Self.units(of: piece.text)
        let byVoice = shareOfVoice(before: cutoff, from: start, to: end)
        guard units.count > 1 else {
            if let byVoice { return byVoice < 0.5 ? piece.text : nil }
            return (start + end) / 2 >= cutoff ? piece.text : nil
        }
        let shareBefore = byVoice ?? (cutoff - start) / (end - start)
        let byShare = Int((Double(units.count) * shareBefore).rounded())
        let dropped = min(units.count, max(byShare, unitsBeforeTheCut[start] ?? 0))
        guard dropped < units.count else { return nil }
        let rest = units.dropFirst(dropped)
        let spaced = piece.text.contains(where: \.isWhitespace)
        return " " + rest.joined(separator: spaced ? " " : "")
    }

    /// The share of the voice heard between `start` and `end` that came before the cut; nil when too little voice was heard to say.
    private func shareOfVoice(before cut: Double, from start: Double, to end: Double) -> Double? {
        guard let voice else { return nil }
        let before = voice.voiced(from: start, to: cut)
        let after = voice.voiced(from: cut, to: end)
        guard before + after >= Self.enoughVoice else { return nil }
        return before / (before + after)
    }

    /// Less voice than this in a piece says nothing about where its words were said.
    static let enoughVoice = 0.3

    /// Words of a piece, or its characters where the script writes no spaces between words (Thai, Chinese, Japanese).
    private static func units(of text: String) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count <= 1, WordSegmenter.containsUnspacedScript(text) else { return words }
        return text.filter { !$0.isWhitespace }.map(String.init)
    }
}
