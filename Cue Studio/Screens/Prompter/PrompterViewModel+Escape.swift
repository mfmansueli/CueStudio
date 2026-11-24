//
//  PrompterViewModel+Escape.swift
//  Cue Studio
//

import Foundation

/// VoiceOver's escape on the recorder (`PrompterView`, `ScreenEscape`). It never touches a take: while one records, starts or is being filed it
/// does nothing (Stop is the way to end it); a countdown is cancelled, as its ✕ does, before anything is recorded; otherwise the recorder closes,
/// as ✕ does. The first flight's practice has no ✕ (its two buttons are its ways out), so escape does nothing there either.
extension PrompterViewModel {
    /// Runs VoiceOver's escape.
    /// - Returns: true when the recorder should close (the view closes it, as ✕ does).
    func escape() -> Bool {
        if isRecording || isStartingTake || isSavingTake || isPractice { return false }
        if countdown != nil {
            cancelCountdown()
            return false
        }
        return true
    }
}
