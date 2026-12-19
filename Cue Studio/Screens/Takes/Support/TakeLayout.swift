//
//  TakeLayout.swift
//  Cue Studio
//

import Foundation

/// How the Takes tab shows its videos: a list, as it comes (owner, 19/12/2026: a title, its takes and its step read at a glance), or a 9:16 grid.
nonisolated enum TakeLayout: String, CaseIterable, Identifiable, Sendable {
    case grid, list

    /// What Takes shows until the creator picks.
    static let standard: TakeLayout = .list

    /// The layout kept (`DefaultsKey.takesLayout`): the creator's pick, or the standard one without a pick or with one this version can't read.
    init(kept value: String?) {
        self = value.flatMap(TakeLayout.init(rawValue:)) ?? .standard
    }

    var id: String { rawValue }

    var label: String {
        switch self {
        case .grid: String(localized: "Grid")
        case .list: String(localized: "List")
        }
    }

    var systemImage: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}
