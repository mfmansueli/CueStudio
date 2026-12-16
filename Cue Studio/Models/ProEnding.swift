//
//  ProEnding.swift
//  Cue Studio
//

import Foundation

/// Until when Cue Pro lasts for a creator whose subscription won't renew (cancelled, or a free code with the renewal off): said where Cue
/// already says they are on Pro (the Profile's plan card, Settings › Cue Pro). While it renews, or when the App Store doesn't say, nothing is.
nonisolated enum ProEnding {
    /// The day Pro ends, or nil when there is none to say.
    /// - Parameters:
    ///   - isSubscribed: the subscription's renewal state is the plain "subscribed": in the billing grace period and retry Apple is still
    ///     trying to renew it, and its own expiry has passed.
    ///   - willAutoRenew: from the verified renewal info; nil when it is missing or couldn't be verified. A plan change waiting for the next
    ///     period still renews.
    static func date(isSubscribed: Bool, willAutoRenew: Bool?, expiration: Date?, now: Date) -> Date? {
        guard isSubscribed, willAutoRenew == false, let expiration, expiration > now else { return nil }
        return expiration
    }

    /// "Until Mar 16"; nil once that moment has passed (the screen stayed open past it).
    static func label(until date: Date?, now: Date = .now, locale: Locale = .interface) -> String? {
        guard let date, date > now else { return nil }
        return String(localized: "Until \(day(date, now: now, locale: locale))")
    }

    /// Day and month in the interface's language, with the year when it isn't this one. Subscriptions run on the Gregorian calendar, whatever
    /// calendar the iPhone's region counts in.
    static func day(_ date: Date, now: Date, locale: Locale, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().locale(locale)
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
        style.calendar = calendar
        style.timeZone = timeZone
        return date.formatted(style)
    }
}
