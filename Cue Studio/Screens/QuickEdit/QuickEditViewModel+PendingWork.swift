//
//  QuickEditViewModel+PendingWork.swift
//  Cue Studio
//

import Foundation

/// The work Done waits for (`EditorPendingWork`), out of the view model's file, which was at its edge.
extension QuickEditViewModel {
    /// Work started here that changes the edit when it ends, the first that runs (`EditorPendingWork`).
    var pendingWork: EditorPendingWork? {
        if captions.captionState.isWorking { return .captions }
        if captions.translationState.isWorking { return .translation }
        if overlays.isTracking { return .tracking }
        if blur.isFollowing { return .blurArea }
        if jobs.isRunning(.pauses) { return .pauses }
        if jobs.isRunning(where: Self.makesAClip) { return .clip }
        if jobs.isRunning(.auto) { return .auto }
        return nil
    }

    private nonisolated static func makesAClip(_ kind: EditorJobs.Kind) -> Bool {
        switch kind {
        case .reverse, .importing, .tool: true
        default: false
        }
    }
}
