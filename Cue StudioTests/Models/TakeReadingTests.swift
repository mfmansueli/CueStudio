//
//  TakeReadingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What a take read and the video it belongs to, in the library's file.
@Suite("TakeReading")
struct TakeReadingTests {
    private let script = ContinuationData.script()

    @Test func itIsKeptWithTheTake() throws {
        let take = ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte", heard: false)
        let back = try JSONDecoder().decode(Take.self, from: JSONEncoder().encode(take))
        #expect(back.reading == take.reading && back.part == take.part && back.part != nil)
        #expect(back.reading?.start.paragraph == 1)
        #expect(back.reading?.end == ScriptPlace(paragraph: 2, character: 0))
    }

    /// A library from the version before opens as it was, and a place written another way never hides its take.
    @Test func aTakeWithoutItOrWithOneThatCantBeReadStillOpens() throws {
        let take = ContinuationData.take(1, of: script, until: nil)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(take)) as? [String: Any])
        json["reading"] = nil
        json["part"] = nil
        let old = try JSONDecoder().decode(Take.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.id == take.id && old.reading == nil && old.part == nil)
        json["reading"] = ["start": "somewhere"]
        json["part"] = ["video": 3]
        let odd = try JSONDecoder().decode(Take.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(odd.id == take.id && odd.reading == nil && odd.part == nil)
    }
}
