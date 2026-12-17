//
//  ScriptPlaceFinderTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The place a take stopped at, found again in a script edited since.
@Suite("ScriptPlaceFinder")
struct ScriptPlaceFinderTests {
    private let read = "I wake up early every single day. Then I open the window and breathe slowly. Coffee comes last, after a glass of water."

    /// The words the next take would start with, after one that stopped before `stop`.
    private func goesOn(before stop: String, in now: String) -> String? {
        let old = ScriptWords(text: read), new = ScriptWords(text: now)
        let wanted = ScriptWords.tokens(in: stop)
        let word = old.tokens.indices.first { old.tokens[$0...].starts(with: wanted) } ?? old.count
        return ScriptPlaceFinder(read: old, now: new).end(before: word).map { new.tokens[$0...].prefix(3).joined(separator: " ") }
    }

    @Test func theSameTextKeepsItsPlace() {
        #expect(goesOn(before: "Then I open", in: read) == "then i open")
        #expect(goesOn(before: "Then I open", in: read.replacingOccurrences(of: "Then", with: "[smile] Then")) == "then i open")
    }

    @Test func wordsAddedOrCutBeforeItDontMoveIt() {
        #expect(goesOn(before: "Then I open", in: "Hello everyone, welcome back to my channel.\n\n" + read) == "then i open")
        #expect(goesOn(before: "Coffee comes", in: read.replacingOccurrences(of: "I wake up early every single day. ", with: "")) == "coffee comes last")
    }

    @Test func aSentenceAddedWhereItStoppedIsReadToo() {
        let now = read.replacingOccurrences(of: "Then I open", with: "My dog wakes me. Then I open")
        #expect(goesOn(before: "Then I open", in: now) == "my dog wakes")
    }

    @Test func wordsChangedAfterItDontMatter() {
        let now = read.replacingOccurrences(of: "Then I open the window and breathe slowly.", with: "A cold shower follows.")
        #expect(goesOn(before: "Then I open", in: now) == "a cold shower")
    }

    @Test func aSentenceReadAndRewrittenGoesOnWithTheNext() {
        let now = read.replacingOccurrences(of: "I wake up early every single day.", with: "Mornings start at five.")
        #expect(goesOn(before: "Then I open", in: now) == "then i open")
    }

    @Test func aRewrittenScriptHasNoPlaceToTrust() {
        #expect(goesOn(before: "Then I open", in: "Three mistakes kill your videos. The first one is talking about yourself before the problem.") == nil)
        #expect(goesOn(before: "Then I open", in: "") == nil)
    }

    @Test func theEndGoesOnWithWhatWasWrittenAfterIt() {
        #expect(goesOn(before: "nothing of this", in: read + " See you tomorrow.") == "see you tomorrow")
        let old = ScriptWords(text: read), new = ScriptWords(text: read.replacingOccurrences(of: "early ", with: ""))
        #expect(ScriptPlaceFinder(read: old, now: new).end(before: old.count) == new.count)
    }

    /// A start keeps to the word it began with, not to what was written in before it.
    @Test func aStartIsTheWordItBeganWith() {
        let old = ScriptWords(text: read), new = ScriptWords(text: read.replacingOccurrences(of: "Then I open", with: "My dog wakes me. Then I open"))
        #expect(ScriptPlaceFinder(read: old, now: new).start(at: 7).map { new.tokens[$0] } == "then")
        #expect(ScriptPlaceFinder(read: old, now: new).start(at: 0) == 0)
    }
}
