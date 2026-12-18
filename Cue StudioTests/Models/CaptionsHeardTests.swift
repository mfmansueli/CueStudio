//
//  CaptionsHeardTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Lines heard in each recording an edit plays, put together.
@Suite("CaptionsHeard")
struct CaptionsHeardTests {
    private func line(_ text: String, at start: TimeInterval) -> CaptionCue {
        CaptionCue(words: [CaptionWord(text: text, start: start, end: start + 0.5)])
    }

    private func heard(_ lines: [CaptionCue], unheard: [String]? = nil) -> CaptionOutcome {
        var transcript = CaptionTranscript(words: lines.flatMap(\.words), languageCode: "en")
        transcript.unheardLanguages = unheard
        return .captions(lines, transcript: transcript)
    }

    @Test func eachLineSaysItsRecordingAndTheyComeInTheOrderSaid() {
        let part = UUID()
        let result = CaptionsHeard([
            (nil, heard([line("one", at: 0), line("three", at: 4)])),
            (part, heard([line("two", at: 2)])),
        ])
        #expect(result.lines.map(\.text) == ["one", "two", "three"])
        #expect(result.lines.map(\.sourceID) == [nil, part, nil])
        #expect(result.takeTranscript?.sourceID == nil && result.takeTranscript?.words.count == 2)
        #expect(result.others.map(\.sourceID) == [part])
    }

    @Test func aRecordingWithoutLinesAddsNothing() {
        let part = UUID()
        let result = CaptionsHeard([(nil, .noSpeech), (part, heard([line("hi", at: 1)])), (UUID(), .noAudio)])
        #expect(result.lines.map(\.sourceID) == [part])
        #expect(result.takeTranscript == nil)
        #expect(result.others.count == 1)
        #expect(CaptionsHeard([(nil, .noSpeech)]).lines.isEmpty)
    }

    @Test func aLanguageLeftOutIsSaidOnce() {
        let result = CaptionsHeard([
            (nil, heard([line("a", at: 0)], unheard: ["ja", "ko"])), (UUID(), heard([line("b", at: 1)], unheard: ["ja"])),
        ])
        #expect(result.unheardLanguages == ["ja", "ko"])
    }
}
