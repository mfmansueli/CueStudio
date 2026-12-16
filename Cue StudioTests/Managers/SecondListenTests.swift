//
//  SecondListenTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A way of hearing a take that doesn't work on this iPhone gives its place to another, and the creator reads the first one's error
/// only when no other gave a word.
@Suite("SecondListen")
struct SecondListenTests {
    private struct Broken: Error, Equatable { var name: String }
    private let word = TimedWord(text: "video", start: 0, end: 1)

    @Test func whatTheFirstHeardIsEnough() async throws {
        let words = try await SecondListen.words(whenNothingIsHeard: true) { [word] } second: {
            Issue.record("heard twice")
            return []
        }
        #expect(words == [word])
    }

    @Test func theSecondListensWhereTheFirstFails() async throws {
        let words = try await SecondListen.words(whenNothingIsHeard: false) { throw Broken(name: "first") } second: { [word] }
        #expect(words == [word])
    }

    @Test func theFirstsErrorIsTheOneTold() async {
        await #expect(throws: Broken(name: "first")) {
            try await SecondListen.words(whenNothingIsHeard: true) { throw Broken(name: "first") } second: { throw Broken(name: "second") }
        }
        // Nothing heard by the second doesn't say the take is silent: the first couldn't listen.
        await #expect(throws: Broken(name: "first")) {
            try await SecondListen.words(whenNothingIsHeard: true) { throw Broken(name: "first") } second: { [] }
        }
    }

    @Test func nothingHeardIsHeardAgainOnlyWhenAsked() async throws {
        #expect(try await SecondListen.words(whenNothingIsHeard: true) { [] } second: { [word] } == [word])
        #expect(try await SecondListen.words(whenNothingIsHeard: true) { [] } second: { throw Broken(name: "second") } == [])
        #expect(try await SecondListen.words(whenNothingIsHeard: false) { [] } second: { [word] } == [])
    }

    @Test func aStopNeverListensAgain() async {
        await #expect(throws: CancellationError.self) {
            try await SecondListen.words(whenNothingIsHeard: true) { throw CancellationError() } second: {
                Issue.record("listened after a stop")
                return [word]
            }
        }
    }
}
