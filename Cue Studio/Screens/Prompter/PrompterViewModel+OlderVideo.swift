//
//  PrompterViewModel+OlderVideo.swift
//  Cue Studio
//

import Foundation

extension PrompterViewModel {
    /// A review opened on a take of an older video (Takes, a notification): ‹ and Record again go on in that video, not the newest. Nil for
    /// a take of the newest video, or one with no video of its own.
    var olderVideoUnderReview: UUID? {
        guard let take = reviewingTake, let video = take.videoKey.video, let scriptID = take.scriptID,
              take.videoKey != takes.currentVideo(ofScript: scriptID, platform: take.platform) else { return nil }
        return video
    }
}
