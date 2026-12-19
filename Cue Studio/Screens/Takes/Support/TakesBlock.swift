//
//  TakesBlock.swift
//  Cue Studio
//

import Foundation

/// One section of Takes as it is drawn: a moment of To finish ("Editing · 23", its first videos and "Show all 23 ›"), a date of Finished
/// ("Yesterday · 1"), the closed "Waiting over a month · 14", or a half of the search's results ("To finish · 2"). Pure.
nonisolated struct TakesBlock: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case moment(TakeMoment)
        case day(TakeDay)
        /// Videos to finish no one touched for over a month: closed, a way in instead of cards.
        case waiting(since: Date)
        case search(TakeShelf)
    }

    let kind: Kind
    /// The videos drawn: at most `TakeLayout.shownPerMoment` of a moment, none of the waiting ones.
    let videos: [TakeVideo]
    /// How many videos the section holds.
    let total: Int

    var id: String {
        switch kind {
        case .moment(let moment): "moment.\(moment.key)"
        case .day(let day): "day.\(day.id)"
        case .waiting: "waiting"
        case .search(let shelf): "search.\(shelf.rawValue)"
        }
    }

    /// "Editing", "Yesterday", "Waiting over a month", "To finish".
    var title: String {
        switch kind {
        case .moment(let moment): moment.title
        case .day(let day): day.label()
        case .waiting: String(localized: "Waiting over a month")
        case .search(let shelf): shelf.title
        }
    }

    /// Videos the section holds and doesn't draw: "Show all 23 ›" opens it alone.
    var hiddenCount: Int { total - videos.count }

    var focus: TakesFocus? {
        switch kind {
        case .moment(let moment): .moment(moment)
        case .waiting: .waiting
        case .day, .search: nil
        }
    }
}
