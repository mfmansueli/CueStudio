//
//  TakesFocus.swift
//  Cue Studio
//

import Foundation

/// One section of To finish open on its own screen: "Show all 23 ›" on a moment, or "Show these 14 videos" under Waiting over a month.
nonisolated enum TakesFocus: Hashable, Identifiable, Sendable {
    case moment(TakeMoment)
    case waiting

    var id: String {
        switch self {
        case .moment(let moment): moment.key
        case .waiting: "waiting"
        }
    }

    var title: String {
        switch self {
        case .moment(let moment): moment.title
        case .waiting: String(localized: "Waiting over a month")
        }
    }
}
