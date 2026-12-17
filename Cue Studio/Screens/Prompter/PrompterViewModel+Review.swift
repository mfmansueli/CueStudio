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
    /// "Pick your best take" first, unless the script is being recorded in parts (`TakeParts`); a single take (or a freestyle one,
    /// which has no siblings) goes straight to its review.
    func shouldPickBest(after take: Take) -> Bool {
        guard !take.isFreestyle else { return false }
        let siblings = takes.takes(in: take.videoKey)
        guard siblings.count > 1, !siblings.contains(where: \.isBest) else { return false }
        // Parts of one video aren't versions to choose from; ✦ on the review still compares them.
        guard TakeContinuation.pickWaitsForWholeTakes else { return true }
        return !takes.parts(of: take, script: script).isInParts
    }

    /// The video this session's takes join: of the script's takes for the network this session records for (`platform`, which every new
    /// take is filed with), the one the newest is in (`TakeVideoKey.current`). Nil in Freestyle, where every take is a video of its own.
    var recordingVideo: TakeVideoKey? {
        guard let scriptID else { return nil }
        // "New video" (`startNewVideo`): this session's takes are a video of their own.
        if let startedVideo { return .script(scriptID, platform, video: startedVideo) }
        return takes.currentVideo(ofScript: scriptID, platform: platform)
    }

    /// The camera recorded in less than was asked for (no 4K at 60 fps on this camera): said once per format this session, so the take's
    /// "1080p" isn't a surprise and nobody exports it in 4K hoping for more.
    func tellIfFormatDiffers(_ take: Take) {
        let asked = session.camera
        guard take.resolution != asked.resolution || take.frameRate != asked.frameRate else { return }
        let key = "\(asked.resolution.rawValue)-\(asked.frameRate.rawValue)>\(take.resolution.rawValue)-\(take.frameRate.rawValue)"
        guard !toldFormats.contains(key) else { return }
        toldFormats.insert(key)
        let message = String(
            localized: "Recorded in \(take.resolution.label) at \(take.frameRate.rawValue) fps · This camera can’t do \(asked.resolution.label) at \(asked.frameRate.rawValue) fps"
        )
        toast.show(message, kind: .problem)
    }
}
