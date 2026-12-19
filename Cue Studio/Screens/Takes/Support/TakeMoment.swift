//
//  TakeMoment.swift
//  Cue Studio
//

import Foundation

/// Where a video still to finish waits, in the order the work goes (6.2, To finish): parts to put together, takes to pick from, an edit to
/// finish, a video ready to post. A shared video has none: it is in Shared.
nonisolated enum TakeMoment: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case putTogether, pick, editing, ready

    var id: Int { rawValue }

    /// The moment a video waits at; nil once it is shared.
    init?(_ video: TakeVideo) {
        switch video.stage {
        case .shared: return nil
        case .pick: self = .pick
        // Parts a draft already has together are an open edit like any other (`TakeVideo.draftHoldsParts`).
        case .edit: self = video.waitsToBePutTogether ? .putTogether : .editing
        case .ready: self = .ready
        }
    }

    /// The section's title: "Put together", "Pick a take", "Editing", "Ready to post".
    var title: String {
        switch self {
        case .putTogether: String(localized: "Put together")
        case .pick: String(localized: "Pick a take")
        case .editing: String(localized: "Editing")
        case .ready: String(localized: "Ready to post")
        }
    }

    /// For identifiers: "putTogether", "pick", "editing", "ready".
    var key: String {
        switch self {
        case .putTogether: "putTogether"
        case .pick: "pick"
        case .editing: "editing"
        case .ready: "ready"
        }
    }
}
