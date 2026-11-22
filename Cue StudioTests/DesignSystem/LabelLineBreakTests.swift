//
//  LabelLineBreakTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

/// `LabelLineBreak`: a long name goes on two even lines between words, never inside one (owner, 02/11/2026).
@Suite("LabelLineBreak")
struct LabelLineBreakTests {
    @Test func aNameOfSeveralWordsBreaksBetweenThemEvenly() {
        #expect(LabelLineBreak.twoLines("Voce fuori campo") == "Voce fuori\ncampo")
        #expect(LabelLineBreak.twoLines("Dissolvenza incrociata") == "Dissolvenza\nincrociata")
    }

    /// Japanese has no spaces: the break falls between its words.
    @Test func aLanguageWithoutSpacesBreaksBetweenWords() throws {
        let lines = try #require(LabelLineBreak.twoLines("スライドするボックス"))
        #expect(lines.contains("\n"))
        #expect(lines.replacingOccurrences(of: "\n", with: "") == "スライドするボックス")
    }

    @Test func oneWordOrALineWithoutLettersDoesNotBreak() {
        #expect(LabelLineBreak.twoLines("Unschärfebereich") == nil)
        #expect(LabelLineBreak.twoLines("Clip 2") == nil)
        #expect(LabelLineBreak.twoLines("@gebruikersnaam") == nil)
    }
}
