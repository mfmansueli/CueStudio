//
//  ProEndingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// When Cue says until when Pro lasts, and how the day is written.
@Suite("ProEnding")
struct ProEndingTests {
    /// 12 March 2027, 12:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_804_852_800)
    private var inFourDays: Date { now.addingTimeInterval(4 * 86_400) }

    private func day(_ date: Date, _ locale: String) throws -> String {
        ProEnding.day(date, now: now, locale: Locale(identifier: locale), timeZone: try #require(TimeZone(identifier: "UTC")))
    }

    @Test func aSubscriptionThatWontRenewEndsAtItsExpiry() {
        #expect(ProEnding.date(isSubscribed: true, willAutoRenew: false, expiration: inFourDays, now: now) == inFourDays)
    }

    @Test func nothingIsSaidWhileItRenewsOrTheAppStoreDoesntSay() {
        #expect(ProEnding.date(isSubscribed: true, willAutoRenew: true, expiration: inFourDays, now: now) == nil)
        #expect(ProEnding.date(isSubscribed: true, willAutoRenew: nil, expiration: inFourDays, now: now) == nil, "missing or unverified")
        #expect(ProEnding.date(isSubscribed: true, willAutoRenew: false, expiration: nil, now: now) == nil)
    }

    /// The billing grace period and retry: Apple is still trying, and the expiry has passed.
    @Test func nothingIsSaidInTheGracePeriodNorAboutADatePast() {
        #expect(ProEnding.date(isSubscribed: false, willAutoRenew: false, expiration: inFourDays, now: now) == nil)
        #expect(ProEnding.date(isSubscribed: true, willAutoRenew: false, expiration: now.addingTimeInterval(-60), now: now) == nil)
        #expect(ProEnding.label(until: now.addingTimeInterval(-60), now: now) == nil, "the screen stayed open past the end")
        #expect(ProEnding.label(until: nil, now: now) == nil)
    }

    @Test func theDayIsWrittenInTheLanguageAndTheYearOnlyWhenItIsAnother() throws {
        let nextYear = now.addingTimeInterval(365 * 86_400)
        #expect(try day(inFourDays, "en_US") == "Mar 16")
        #expect(try day(inFourDays, "en_GB") == "16 Mar")
        #expect(try day(inFourDays, "fr_FR") == "16 mars")
        #expect(try day(nextYear, "en_US") == "Mar 11, 2028")
        #expect(ProEnding.label(until: inFourDays, now: now, locale: Locale(identifier: "en_US"))?.hasPrefix("Until Mar 1") == true)
    }

    /// An iPhone whose region counts in another calendar still reads the subscription's own day and year.
    @Test func theDayIsGregorianWhateverTheRegionsCalendar() throws {
        let nextYear = now.addingTimeInterval(365 * 86_400)
        #expect(try day(nextYear, "th_TH").contains("2028"))
        #expect(try day(nextYear, "en_SA@calendar=islamic-umalqura").contains("2028"))
    }
}
