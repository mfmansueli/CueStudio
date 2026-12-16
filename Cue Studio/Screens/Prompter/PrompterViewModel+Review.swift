//
//  PrompterViewModel+Review.swift
//  Cue Studio
//

import Foundation

extension PrompterViewModel {
    /// The last take's review. During the countdown (Last take stays reachable with VoiceOver, Full Keyboard Access or Switch Control)
    /// the countdown stops first, so no take starts behind the review; while a take starts, nothing opens.
    func openLastTake() {
        guard let lastTake, !isRecording, !isStartingTake else { return }
        if countdown != nil { cancelCountdown() }
        pause()
        reviewingTake = lastTake
    }

    /// A review opened over the recorder: nothing listens behind it, and what was set so far is remembered, so a recorder opened over the
    /// review's editor ("+" › Camera) reads as this one does.
    func reviewOpened() {
        stopVoiceMonitoring()
        rememberPrompterSettings()
    }

    /// 04 · F3: a stop that leaves two takes or more in the take's video (its script, the network it was recorded for) and no ★ opens
    /// "Pick your best take" first; a single take (or a freestyle one, which has no siblings) goes straight to its review.
    func shouldPickBest(after take: Take) -> Bool {
        guard !take.isFreestyle else { return false }
        let siblings = takes.takes(in: take.videoKey)
        return siblings.count > 1 && !siblings.contains(where: \.isBest)
    }

    /// The video this session's takes join: the script's takes for the network this session records for (`platform`, which every new
    /// take is filed with). Nil in Freestyle, where every take is a video of its own.
    var recordingVideo: TakeVideoKey? {
        scriptID.map { TakeVideoKey.script($0, platform) }
    }
}
