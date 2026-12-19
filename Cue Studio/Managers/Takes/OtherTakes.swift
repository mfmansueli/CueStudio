//
//  OtherTakes.swift
//  Cue Studio
//

import Foundation

/// The takes "Delete 2 other takes" offers once the creator picked a video's best one (owner, 19/12/2026): the versions the pick left behind,
/// never work. Pure.
nonisolated enum OtherTakes {
    /// The takes of `video` besides `best`, without the ones that hold something of the creator's: an edit kept with Done, an edit left open
    /// (`hasDraft`), or a video already saved or shared. None in a video recorded in parts, where each take is a piece of it.
    /// - Parameter script: the video's script as it is now; nil reads the text its takes read (`TakeParts`).
    static func deletable(besides best: UUID, in video: [Take], script: Script?, hasDraft: (UUID) -> Bool) -> [Take] {
        guard video.contains(where: { $0.id == best && $0.isBest }), !isInParts(video, script: script) else { return [] }
        return video.filter { $0.id != best && !holdsWork($0, hasDraft: hasDraft) }
    }

    /// The take holds something of the creator's: an edit kept with Done, an edit left open, or a video already saved or shared. Nor does the
    /// trash in the preview of a part's takes ask about one (`BeforeYouEditViewModel.canDelete`).
    static func holdsWork(_ take: Take, hasDraft: (UUID) -> Bool) -> Bool {
        take.isEdited || take.isExported || hasDraft(take.id)
    }

    /// Recorded in parts, or one part so far with words still to record: what Takes shows as parts (`TakeVideo.isInParts`).
    static func isInParts(_ video: [Take], script: Script?) -> Bool {
        TakeParts(video: video, script: script)?.isInParts == true || TakeParts.lonePart(video: video, script: script) != nil
    }
}
