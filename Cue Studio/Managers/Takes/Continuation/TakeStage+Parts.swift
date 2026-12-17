//
//  TakeStage+Parts.swift
//  Cue Studio
//

import Foundation

extension TakeStage {
    /// A video's stage, recorded in parts or not (`TakeParts`): the one Takes, the review, Scripts and the reminders all say.
    /// - Parameter script: the video's script as it is now; nil reads the text its takes read.
    init(video takes: [Take], hasDraft: (UUID) -> Bool, script: Script? = nil) {
        self.init(takes: takes, hasDraft: hasDraft, isInParts: TakeParts(video: takes, script: script)?.isInParts == true)
    }
}
