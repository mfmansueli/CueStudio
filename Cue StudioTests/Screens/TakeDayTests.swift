//
//  TakeDayTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The Takes sections by date: Today, Yesterday, This week (from where the creator's week starts), This month, then the months.
@Suite("TakeDay")
struct TakeDayTests {
    /// Wednesday 16 December 2026, 10:00 UTC.
    private let now = date(2026, 12, 16, 10)

    private static func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar(firstWeekday: 1).date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func day(_ date: Date, firstWeekday: Int = 1, now: Date? = nil) -> TakeDay {
        TakeDay(date: date, now: now ?? self.now, calendar: Self.calendar(firstWeekday: firstWeekday))
    }

    @Test func todayYesterdayThisWeekThisMonth() {
        #expect(day(Self.date(2026, 12, 16, 8)) == .today)
        #expect(day(Self.date(2026, 12, 15)) == .yesterday)
        #expect(day(Self.date(2026, 12, 14)) == .thisWeek, "Monday")
        #expect(day(Self.date(2026, 12, 2)) == .thisMonth)
    }

    /// Sunday the 13th is this week where weeks start on Sunday, and earlier this month where they start on Monday.
    @Test func theWeekStartsWhereTheCalendarStartsIt() {
        #expect(day(Self.date(2026, 12, 13), firstWeekday: 1) == .thisWeek)
        #expect(day(Self.date(2026, 12, 13), firstWeekday: 2) == .thisMonth)
    }

    @Test func aWeekGoesOnAcrossTheNewYear() {
        #expect(day(Self.date(2026, 12, 29), now: Self.date(2027, 1, 1)) == .thisWeek)
        #expect(day(Self.date(2026, 12, 20), now: Self.date(2027, 1, 1)) == .month(year: 2026, month: 12, isThisYear: false))
    }

    @Test func olderVideosGoUnderTheirMonthWithTheYearOnlyWhenItIsAnother() {
        let november = day(Self.date(2026, 11, 20))
        let october = day(Self.date(2025, 10, 12))
        #expect(november == .month(year: 2026, month: 11, isThisYear: true))
        #expect(october == .month(year: 2025, month: 10, isThisYear: false))
        let calendar = Self.calendar(firstWeekday: 1)
        #expect(november.label(calendar: calendar, locale: Locale(identifier: "en_US")) == "November")
        #expect(october.label(calendar: calendar, locale: Locale(identifier: "en_US")) == "October 2025")
        #expect(october.label(calendar: calendar, locale: Locale(identifier: "pt_BR")) == "outubro de 2025")
    }

    @Test func sectionsComeNewestFirst() {
        let calendar = Self.calendar(firstWeekday: 1)
        let dates = [
            Self.date(2025, 10, 12), Self.date(2026, 12, 2), Self.date(2026, 11, 20), Self.date(2026, 12, 16, 8),
            Self.date(2026, 12, 14), Self.date(2026, 12, 15),
        ]
        let takes = dates.map { TestData.take(scriptID: UUID(), recordedAt: $0) }
        let videos = TakeLibraryFilter.videos(from: takes)
        let days = TakeLibraryFilter().sections(of: videos, now: now, calendar: calendar).map(\.day)
        #expect(days == [
            .today, .yesterday, .thisWeek, .thisMonth,
            .month(year: 2026, month: 11, isThisYear: true), .month(year: 2025, month: 10, isThisYear: false),
        ])
    }
}
