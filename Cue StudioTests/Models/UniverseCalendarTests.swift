//
//  UniverseCalendarTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The universe's year is the Gregorian one on every iPhone (`UniverseYears.calendar`): an iPhone in Saudi Arabia counts in the Islamic
/// calendar by default, and one in Thailand in the Buddhist one, but "◆ SEALED · DEC 31, 2025" and the Year in review mean January to December.
@Suite("Universe calendar")
struct UniverseCalendarTests {
    private let gregorian = Calendar(identifier: .gregorian)

    private func iPhoneCalendar(_ identifier: Calendar.Identifier, _ locale: String, _ zone: String) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.locale = Locale(identifier: locale)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, in zone: String) -> Date {
        var calendar = gregorian
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test(arguments: [
        (Calendar.Identifier.islamicUmmAlQura, "ar_SA", "Asia/Riyadh"),
        (.buddhist, "th_TH", "Asia/Bangkok"),
        (.persian, "fa_IR", "Asia/Tehran"),
        (.japanese, "ja_JP", "Asia/Tokyo"),
    ])
    func theYearIsTheGregorianOneWhateverTheIPhoneCountsIn(identifier: Calendar.Identifier, locale: String, zone: String) {
        let iPhone = iPhoneCalendar(identifier, locale, zone)
        let calendar = UniverseYears.calendar(on: iPhone)
        let now = date(2026, 3, 1, in: zone)
        #expect(calendar.identifier == .gregorian)
        #expect(calendar.timeZone == iPhone.timeZone)
        #expect(UniverseYears.current(now: now, calendar: calendar) == 2026)
        // The iPhone's own calendar would have said another year.
        #expect(iPhone.component(.year, from: now) != 2026)
    }

    @Test func aGregorianIPhoneKeepsItsOwnCalendar() {
        var iPhone = iPhoneCalendar(.gregorian, "it_IT", "Europe/Rome")
        iPhone.firstWeekday = 2
        #expect(UniverseYears.calendar(on: iPhone) == iPhone)
    }

    @Test func theFirstDayOfTheWeekStaysTheIPhones() {
        var iPhone = iPhoneCalendar(.islamicUmmAlQura, "ar_SA", "Asia/Riyadh")
        iPhone.firstWeekday = 7
        #expect(UniverseYears.calendar(on: iPhone).firstWeekday == 7)
    }

    /// On a Saudi iPhone, the 2025 universe is sealed on Dec 31, 2025, the story of 2026 opens on Dec 1, 2026, and the year's months are
    /// January to December.
    @Test func aSaudiIPhoneSealsAndCountsTheGregorianYear() {
        let zone = "Asia/Riyadh"
        let calendar = UniverseYears.calendar(on: iPhoneCalendar(.islamicUmmAlQura, "ar_SA", zone))
        let videos = [
            UniverseVideo(date: date(2025, 12, 20, in: zone), platform: .tiktok),
            UniverseVideo(date: date(2026, 1, 5, in: zone), platform: .reels),
            UniverseVideo(date: date(2026, 3, 9, in: zone), platform: .reels),
        ]
        let content = UniverseContent(videos: videos, topics: [], now: date(2026, 3, 10, in: zone), calendar: calendar)
        #expect(content.liveYear == 2026)
        #expect(content.years == [2025, 2026])
        #expect(UniverseYears.isSealed(2025, now: date(2026, 1, 1, in: zone), calendar: calendar))
        #expect(!UniverseYears.storyIsReady(year: 2026, now: date(2026, 11, 30, in: zone), calendar: calendar))
        #expect(UniverseYears.storyIsReady(year: 2026, now: date(2026, 12, 1, in: zone), calendar: calendar))
        let stats = YearStats(videos: videos, year: 2026, topics: [], calendar: calendar)
        #expect(stats.total == 2)
        #expect(stats.bestMonth == 1 || stats.bestMonth == 3)
    }

    /// The month is named in the calendar given, never in the iPhone's: a date style follows `Calendar.current` unless told
    /// otherwise, which on a Saudi iPhone named an Islamic month on the Year in review's best month.
    @Test func aMonthIsNamedInTheCalendarGiven() {
        let english = Locale(identifier: "en_US")
        let universe = UniverseYears.calendar(on: iPhoneCalendar(.islamicUmmAlQura, "ar_SA", "Asia/Riyadh"))
        #expect(UniverseContent.monthName(3, calendar: universe, locale: english) == "March")
        #expect(UniverseContent.monthName(12, calendar: universe, locale: english) == "December")
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        islamic.timeZone = universe.timeZone
        #expect(UniverseContent.monthName(3, calendar: islamic, locale: english) != "March")
    }
}
