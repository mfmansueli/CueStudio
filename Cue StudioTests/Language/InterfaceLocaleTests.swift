//
//  InterfaceLocaleTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The interface's numbers follow the digits chosen in Settings › Language & Region › Numbers when the interface writes the
/// iPhone's language (the Arabic store pictures, 20/11: « قبل ٥ ساعات » and « ١× » beside timers reading « 00:19 »).
@Suite("InterfaceLocale")
struct InterfaceLocaleTests {
    private let arabic = Locale.Language(identifier: "ar")
    private let fiveHoursAgo = Date(timeIntervalSinceNow: -5 * 3600)

    /// Western digits chosen for Arabic reach the script list's "5 hours ago" and the prompter's speed.
    @Test func westernDigitsChosenForArabicReachTheInterface() {
        let locale = Locale.interface(writing: arabic, on: Locale(identifier: "ar_SA@numbers=latn"))
        #expect(5.formatted(.number.locale(locale)) == "5")
        #expect(ScriptRowLine.ago(fiveHoursAgo, locale: locale).contains("5"))
        #expect(!ScriptRowLine.ago(fiveHoursAgo, locale: locale).contains("٥"))
    }

    /// Without a choice, Arabic in Saudi Arabia keeps its own digits, as iOS draws them.
    @Test func arabicWithoutAChoiceKeepsItsDigits() {
        let locale = Locale.interface(writing: arabic, on: Locale(identifier: "ar_SA"))
        #expect(5.formatted(.number.locale(locale)) == "٥")
    }

    /// Digits chosen for the iPhone's language never reach an interface in another language.
    @Test func digitsChosenForAnotherLanguageStayThere() {
        let english = Locale.interface(writing: Locale.Language(identifier: "en"), on: Locale(identifier: "ar_SA@numbers=arab"))
        #expect(5.formatted(.number.locale(english)) == "5")
        #expect(english.region == Locale.Region("SA"))
    }

    /// The region stays the iPhone's, whatever the interface's language ("en" in Italy formats as English in Italy).
    @Test func theRegionIsTheIPhones() {
        let locale = Locale.interface(writing: Locale.Language(identifier: "en"), on: Locale(identifier: "it_IT"))
        #expect(locale.region == Locale.Region("IT"))
        #expect(locale.language.languageCode == "en")
    }
}
