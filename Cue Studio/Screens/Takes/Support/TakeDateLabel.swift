//
//  TakeDateLabel.swift
//  Cue Studio
//

import Foundation

/// The date on a video's card and row (6.2): "Dec 17", and with the year when it isn't this one, "Mar 9, 2025", in the interface's
/// language. The day of the video's newest recording.
nonisolated enum TakeDateLabel {
    static func short(_ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .interface) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar).month(.abbreviated).day()
        return calendar.isDate(date, equalTo: now, toGranularity: .year) ? date.formatted(style) : date.formatted(style.year())
    }
}
