//
//  TakeShelf.swift
//  Cue Studio
//

import Foundation

/// The two halves of Takes (6.2): what is still to finish, and what is shared.
nonisolated enum TakeShelf: String, CaseIterable, Identifiable, Hashable, Sendable {
    case toFinish, shared

    var id: String { rawValue }

    /// The control's segment: "To finish 5", "Shared 12".
    func label(count: Int) -> String {
        switch self {
        case .toFinish: String(localized: "To finish \(count)")
        case .shared: String(localized: "Shared \(count)")
        }
    }

    /// A search result's section: "To finish", "Shared".
    var title: String {
        switch self {
        case .toFinish: String(localized: "To finish")
        case .shared: String(localized: "Shared")
        }
    }

    func holds(_ video: TakeVideo) -> Bool {
        (video.stage == .shared) == (self == .shared)
    }
}
