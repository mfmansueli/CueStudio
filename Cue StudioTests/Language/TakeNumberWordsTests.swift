//
//  TakeNumberWordsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A take keeps its number only as a name: the review's title, Takes, the rows of Before you edit, a clip's name, the script's strip.
/// What Cue says (toasts, lines on a screen) names no take by its number: a video in parts has many, and "Take 6" tells the creator
/// nothing about which part it is (ux-situacoes rule 6). Reads the compiled Portuguese table of the app the tests run in (the English one
/// holds only the keys that aren't their own English): its keys are the English.
@MainActor
@Suite("Take numbers only as names")
struct TakeNumberWordsTests {
    /// Every string with a take's number, each one a name. A new one is a sentence that should say the part's words instead,
    /// unless it is a name too, and then it goes here.
    private static let names: Set<String> = [
        "Take %lld", "TAKE %lld", "Take %lld of %lld", "TAKE %lld OF %lld", "%@ · Take %lld", "Take %lld · %@",
        "Changed since take %lld",
    ]

    @Test func noSentenceNamesATakeByItsNumber() throws {
        let path = try #require(Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "pt"))
        let table = try #require(NSDictionary(contentsOfFile: path) as? [String: String])
        let withANumber = table.keys.filter { $0.range(of: #"(?i)\btake %(?:\d+\$)?lld"#, options: .regularExpression) != nil }
        #expect(!withANumber.isEmpty, "the names are read")
        #expect(Set(withANumber).subtracting(Self.names).sorted() == [])
    }

    /// What the editor says while it puts a video in parts together, or brings in a part recorded later.
    @Test func theEditorsPartsWordsNameNoTake() {
        let said = [
            PartsWords.puttingTogether(3), PartsWords.notFound(1), PartsWords.cuttingPauses, PartsWords.pausesCut(4),
            PartsWords.noLongPauses, PartsWords.pausesUnreliable, PartsWords.couldNotCleanUp, PartsWords.newPartInOrder,
            PartsWords.newPartAtTheEnd,
        ]
        for words in said { #expect(words.range(of: #"(?i)\btake\b"#, options: .regularExpression) == nil, "\(words)") }
    }
}
