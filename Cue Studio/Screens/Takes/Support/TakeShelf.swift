//
//  TakeShelf.swift
//  Cue Studio
//

import Foundation

/// The two halves of Takes (6.2): what is still to finish, and what is finished, saved or shared (owner, 19/12/2026).
nonisolated enum TakeShelf: String, CaseIterable, Identifiable, Hashable, Sendable {
    case toFinish, shared

    var id: String { rawValue }

    /// The control's segment: "To finish 5", "Finished 12".
    func label(count: Int) -> String {
        switch self {
        case .toFinish: String(localized: "To finish \(count)")
        case .shared: String(
            localized: "Finished \(count)",
            comment: "Takes: the segment of the videos already saved or shared, with how many, beside To finish. Plural: the finished videos."
        )
        }
    }

    /// A search result's section: "To finish", "Finished".
    var title: String {
        switch self {
        case .toFinish: String(localized: "To finish")
        case .shared: TakeStage.shared.placeTitle
        }
    }

    func holds(_ video: TakeVideo) -> Bool {
        (video.stage == .shared) == (self == .shared)
    }
}
