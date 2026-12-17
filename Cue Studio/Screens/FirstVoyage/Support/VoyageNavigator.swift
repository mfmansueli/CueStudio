//
//  VoyageNavigator.swift
//  Cue Studio
//

import Foundation

/// Where each step of the first voyage starts: Find inspiration to write, the teleprompter to practice (Studio) or to record
/// (Selfie), the review of the take to pick, polish (the editor) or share. The script is the one changed last; the take is the
/// latest, or the best take of its script once there is one.
@MainActor
struct VoyageNavigator {
    let library: ScriptLibraryService
    let takes: TakeLibraryService
    let presentation: PresentationService

    func start(_ step: VoyageStep) {
        switch step {
        case .write:
            // Ideas from the creator's topics, the way in that asks least ("An idea is enough"); a brief used there goes into the dock on
            // Scripts, so Scripts is where it opens.
            presentation.select(.scripts)
            presentation.present(.ideas)
        case .practice:
            presentation.openPrompter(scriptID: latestScript?.id, mode: .studio)
        case .record:
            presentation.openPrompter(scriptID: latestScript?.id, mode: .selfie)
        case .pick:
            guard let take = latestTake else { return }
            presentation.openReview(of: take, then: canCompare ? .pickBest : nil)
        case .polish:
            guard let take = videoTake else { return }
            presentation.openReview(of: take, then: .edit)
        case .share:
            guard let take = videoTake else { return }
            presentation.openReview(of: take, then: .share)
        }
    }

    /// The latest take has siblings in its video to compare with and none is the best yet: Pick opens "Pick the best take". Never the
    /// parts of a video (`TakeParts`): they aren't versions of one another.
    var canCompare: Bool {
        guard let take = latestTake else { return false }
        let siblings = takes.takes(in: take.videoKey)
        return siblings.count > 1 && !siblings.contains(where: \.isBest) && TakeParts(video: siblings, script: nil)?.isInParts != true
    }

    var latestScript: Script? {
        library.scripts.max { $0.updatedAt < $1.updatedAt }
    }

    var latestTake: Take? {
        takes.takes.max { $0.recordedAt < $1.recordedAt }
    }

    /// The take that becomes the video: the best take of the latest take's video, or the latest take.
    var videoTake: Take? {
        guard let latest = latestTake else { return nil }
        return takes.takes(in: latest.videoKey).first(where: \.isBest) ?? latest
    }
}
