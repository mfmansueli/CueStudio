//
//  TakeMoment.swift
//  Cue Studio
//

import Foundation

/// Where a video still to finish waits (6.2, To finish): parts to put together, takes to pick from, an edit to finish, a video ready to post. A
/// video that went out has none: it is in Finished.
nonisolated enum TakeMoment: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case putTogether, pick, editing, ready

    var id: Int { rawValue }

    /// The order To finish shows them in: from the nearest to being posted to the farthest. A creator opens Takes to post, and a video just
    /// marked best goes up, not down.
    static let nearestFirst: [TakeMoment] = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTestTakesWorkOrder") { return allCases }
        #endif
        return [.ready, .editing, .putTogether, .pick]
    }()

    /// The moment a video waits at; nil once it went out.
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
        case .pick: TakeStage.pick.placeTitle
        case .editing: TakeStage.edit.placeTitle
        case .ready: TakeStage.ready.placeTitle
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
