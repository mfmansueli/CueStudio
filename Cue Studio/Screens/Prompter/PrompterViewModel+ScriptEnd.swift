//
//  PrompterViewModel+ScriptEnd.swift
//  Cue Studio
//

import SwiftUI

/// "Stop when script ends" (owner, 18/12/2026). It used to stop 1.2 s after the text reached its end, which could cut the last line and
/// always cut an ending said off the script. Now the take stops only once the creator has finished: after the text's end (with Voice, the
/// last word heard) and 5 s of quiet, counted on the recording card, where a tap keeps the take recording (`ScriptEndCountdown`). A video
/// still short of its length goal asks first, as Stop does. After the first stop of this kind, the review says where to turn it off
/// (`ScriptEndTip`).
extension PrompterViewModel {
    func scriptDidEnd() {
        if isPractice { practiceTextEnded() }
        guard isRecording, session.camera.stopsWhenScriptEnds else { return }
        if hasScript, MonetizationCheck.secondsMissing(elapsed: videoSeconds, preset: preset) != nil {
            showsStopWarning = true
            return
        }
        guard scriptEnd.phase == .idle else { return }
        scriptEnd.textEnded(speaking: isVoiceActive, at: clock())
        autoStopTask?.cancel()
        autoStopTask = Task { [weak self] in
            while await self?.countScriptEnd() == true {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// Each level the voice gate hears: speaking holds the countdown, the next quiet starts it over.
    func noteScriptEndVoice(_ speaking: Bool, at time: TimeInterval) {
        guard scriptEnd.phase != .idle else { return }
        scriptEnd.hear(speaking: speaking, at: time)
    }

    /// A tap on the card's line, or on the picture while it counts: this take records until Stop.
    func keepRecordingPastTheEnd() {
        guard scriptEnd.isShown || scriptEnd.phase == .waitingForSilence else { return }
        scriptEnd.keepRecording()
        autoStopTask?.cancel()
        scriptEndSecondsLeft = nil
        AccessibilityNotification.Announcement(String(localized: "Still recording")).post()
    }

    /// ⤒ or a finger took the text away from its end: nothing counts until it gets there again (a take kept recording stays so).
    func textLeftTheEnd() {
        guard scriptEnd.phase != .kept, scriptEnd.phase != .idle else { return }
        cancelScriptEnd()
    }

    /// The take stopped, started or the recorder left.
    func cancelScriptEnd() {
        autoStopTask?.cancel()
        autoStopTask = nil
        scriptEnd.reset()
        if scriptEndSecondsLeft != nil { scriptEndSecondsLeft = nil }
    }

    /// One step of the countdown: the seconds on the card, the stop when they run out. False when there is nothing more to count.
    private func countScriptEnd() async -> Bool {
        guard isRecording, !Task.isCancelled else { return false }
        let now = clock()
        if scriptEnd.isDone(at: now) {
            scriptEndSecondsLeft = nil
            ScriptEndTip.stoppedAtTheEnd = true
            await stopRecording()
            return false
        }
        let left = scriptEnd.remaining(at: now)
        if left != scriptEndSecondsLeft {
            // Said once as it starts (or starts over): every second would talk over the creator.
            if scriptEndSecondsLeft == nil, let left {
                AccessibilityNotification.Announcement(String(localized: "Script finished · stopping in \(left) · tap to keep recording")).post()
            }
            scriptEndSecondsLeft = left
        }
        return scriptEnd.phase != .kept && scriptEnd.phase != .idle
    }
}
