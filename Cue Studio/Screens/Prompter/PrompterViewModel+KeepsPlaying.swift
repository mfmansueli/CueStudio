//
//  PrompterViewModel+KeepsPlaying.swift
//  Cue Studio
//

import Foundation

/// Only Pause pauses, and the finger wins (owner, 17/12/2026: Back to the top paused the text mid-take with Voice Following, and nobody
/// could tell; mid-take the text wouldn't follow a finger). ⤒ and a finger put the text somewhere else and leave the play state as it
/// was: playing, it goes on from there (the voice waited for again from the word on the guide, Steady after a short beat); paused, it
/// stays paused. While the finger is on the text nothing else moves it.
extension PrompterViewModel {
    /// How long Steady waits, after ⤒ or a finger let go, before it scrolls on: time to find the line.
    static let resumeBeat: TimeInterval = 1

    /// ⤒ (and the remote's or the watch's restart): the text at its first word, playing or paused as it was.
    func rewind() {
        bar.touch()
        let wasPlaying = isPlaying
        textLeftTheEnd()
        rewindText()
        if wasPlaying { goOnPlayingFromHere() }
        toast.show(String(localized: "Back to the top"))
    }

    /// Dragging the text: finger up moves the script forward. Playing, nothing else scrolls it while the finger is on it (`dragEnded`).
    func drag(by translation: Double) {
        textLeftTheEnd()
        letTextMove(translation > 0 ? .back : .forward)
        engine.scroll(by: -translation)
        syncSpeechPosition()
        if isPlaying { fingerOnText = true }
    }

    /// The finger let go of the text (or a trackpad scrolled it). Playing, it goes on from where it was left.
    func dragEnded() {
        guard fingerOnText else { return }
        fingerOnText = false
        guard isPlaying else { return }
        goOnPlayingFromHere()
    }

    /// The text was put somewhere else while it played: nothing predicted or heard before carries over, Voice waits for the next recognized
    /// word (from the word now on the guide, `syncSpeechPosition`, or the first, `rewindText`), and Steady starts after `resumeBeat`.
    func goOnPlayingFromHere() {
        speechLead.reset(to: speechTracker.position)
        heardFirstWord = false
        speechOnset.reset()
        hearsLastWords = false
        resumesAt = clock() + Self.resumeBeat
    }

    /// Steady holds while a finger is on the text and for the beat after it, or after ⤒.
    /// Play, a take starting or ending, leaving: a finger still counted on the text holds it no longer. A drag the system took away
    /// (Notification Center, a call) never reports its end, and the text would wait for it for the rest of the session.
    func letGoOfText() {
        fingerOnText = false
        resumesAt = 0
    }

    var waitsForTheBeat: Bool { fingerOnText || clock() < resumesAt }

    /// Each level heard: a voice going on for a moment while the take records and the text waits asks for ▶ on the card; never more
    /// (pausing to talk freely is the creator's choice: nothing starts by itself).
    func notePausedSpeech(_ speaking: Bool, at time: TimeInterval) {
        pausedSpeech.hear(speaking: speaking, at: time, applies: isRecording && !isPlaying && hasScript && !hearsLastWords)
        if pausedSpeech.isShown != showsPausedHint { showsPausedHint = pausedSpeech.isShown }
    }
}
