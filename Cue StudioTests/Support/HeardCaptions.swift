//
//  HeardCaptions.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What an iPhone heard for every recording the device suites play (`Fixtures/Speech/heard-captions.json`, written from a
/// `CaptionSpeechTests` run by `tools/speech/heard_fixture.py`): the iOS it was heard on, and each reading's words as
/// `CaptionTranscriber` timed them.
struct HeardCaptions {
    struct Reading {
        let name: String
        let words: [TimedWord]
    }

    let heardOn: String
    let readings: [Reading]

    static func load() throws -> HeardCaptions {
        let stored = try JSONDecoder().decode(Stored.self, from: Data(contentsOf: TestBundle.url("heard-captions", "json")))
        return HeardCaptions(
            heardOn: stored.heardOn, readings: stored.readings.map { Reading(name: $0.name, words: $0.words.map(\.word)) }
        )
    }

    /// The file as written.
    private struct Stored: Decodable {
        let heardOn: String
        let readings: [StoredReading]
    }

    private struct StoredReading: Decodable {
        let name: String
        let words: [StoredWord]
    }

    /// A word as written: `[text, start, end, estimated]`.
    private struct StoredWord: Decodable {
        let word: TimedWord

        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            let text = try values.decode(String.self)
            let start = try values.decode(Double.self)
            let end = try values.decode(Double.self)
            word = TimedWord(text: text, start: start, end: end, isEstimated: try values.decode(Bool.self))
        }
    }
}
