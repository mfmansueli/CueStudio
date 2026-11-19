//
//  TimelineCoverLabelTests.swift
//  Cue StudioTests
//

import Testing
import UIKit
@testable import Cue_Studio

/// The cover tile's word fits its 50 pt tile: the Italian "Copertina" and the French "Couverture" were cut on both sides, and
/// "Couverture" still ended "Couvertu…" at a 7.5 pt floor (18/11).
@MainActor
@Suite("Timeline cover label")
struct TimelineCoverLabelTests {
    private let room = TimelineGeometry.coverWidth - TimelineContentView.coverLabelInset * 2

    @Test("A word that fits keeps its size")
    func shortWordKeepsItsSize() {
        let base = TimelineContentView.coverLabelBase
        #expect(TimelineContentView.coverLabelSize(room: room) { 31 * $0 / base } == base)
    }

    @Test("A longer word is drawn smaller, within the tile")
    func longWordShrinksToTheRoom() {
        let base = TimelineContentView.coverLabelBase
        let size = TimelineContentView.coverLabelSize(room: room) { 53 * $0 / base }
        #expect(size < base)
        #expect(53 * size / base <= room)
        #expect(size.truncatingRemainder(dividingBy: 0.5) == 0)
    }

    @Test("It never goes under 7 pt")
    func veryLongWordStopsAtTheFloor() {
        #expect(TimelineContentView.coverLabelSize(room: room) { _ in 200 } == 7)
    }

    @Test("Every language's word is drawn whole in the tile", arguments: CueLanguage.allCases)
    func everyLanguagesWordFits(language: CueLanguage) {
        let word = String(localized: "Cover", writtenIn: language)
        let size = TimelineContentView.coverLabelSize(room: room) { Self.width(of: word, size: $0) }
        #expect(Self.width(of: word, size: size) <= room, "\(language): \(word) at \(size) pt")
    }

    /// The label's width as the timeline draws it: the system font, bold.
    private static func width(of word: String, size: CGFloat) -> CGFloat {
        ceil((word as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .bold)]).width)
    }
}
