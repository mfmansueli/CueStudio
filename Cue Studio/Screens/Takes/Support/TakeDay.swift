//
//  TakeDay.swift
//  Cue Studio
//

import Foundation

/// A section of the Takes library, by a video's newest recording: Today, Yesterday, This week, This month, then each month before
/// ("November", "October 2025": the year only when it isn't this one). The week starts where the creator's calendar starts it.
nonisolated enum TakeDay: Hashable, Identifiable, Sendable {
    case today, yesterday, thisWeek, thisMonth
    /// A month before this one; `isThisYear` drops the year from its name.
    case month(year: Int, month: Int, isThisYear: Bool)

    var id: String {
        switch self {
        case .today: "today"
        case .yesterday: "yesterday"
        case .thisWeek: "thisWeek"
        case .thisMonth: "thisMonth"
        case .month(let year, let month, _): "\(year)-\(month)"
        }
    }

    /// The order of the sections, newest first.
    var rank: Int {
        switch self {
        case .today: Int.min
        case .yesterday: Int.min + 1
        case .thisWeek: Int.min + 2
        case .thisMonth: Int.min + 3
        case .month(let year, let month, _): -(year * 12 + month)
        }
    }

    /// The section's title; a month's name in the interface's language, in `calendar`.
    func label(calendar: Calendar = .current, locale: Locale = .interface) -> String {
        switch self {
        case .today: return String(localized: "Today")
        case .yesterday: return String(localized: "Yesterday")
        case .thisWeek: return String(localized: "This week")
        case .thisMonth: return String(localized: "This month")
        case .month(let year, let month, let isThisYear):
            var calendar = calendar
            calendar.locale = locale
            guard let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return "" }
            var style = Date.FormatStyle(locale: locale, calendar: calendar).month(.wide)
            if !isThisYear { style = style.year() }
            // A title beside "Today" and "Yesterday": "Novembro de 2026", where Portuguese writes "novembro" inside a sentence. Only its
            // first letter ("İ" for Turkish "i"), never every word; a script without capitals stays as it is.
            let name = date.formatted(style)
            return name.prefix(1).uppercased(with: locale) + name.dropFirst()
        }
    }

    init(date: Date, now: Date, calendar: Calendar) {
        if calendar.isDate(date, inSameDayAs: now) {
            self = .today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            self = .yesterday
        } else if calendar.dateInterval(of: .weekOfYear, for: now)?.contains(date) == true {
            self = .thisWeek
        } else if calendar.isDate(date, equalTo: now, toGranularity: .month) {
            self = .thisMonth
        } else {
            let parts = calendar.dateComponents([.year, .month], from: date)
            let year = parts.year ?? 0
            self = .month(year: year, month: parts.month ?? 1, isThisYear: year == calendar.component(.year, from: now))
        }
    }
}
