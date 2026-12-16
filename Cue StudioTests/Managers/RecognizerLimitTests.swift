//
//  RecognizerLimitTests.swift
//  Cue StudioTests
//

import Foundation
import Speech
import Testing
@testable import Cue_Studio

@Suite("RecognizerLimit")
struct RecognizerLimitTests {
    private let refused = NSError(domain: SFSpeechError.errorDomain, code: 16)

    @Test func onlyTheSystemsRefusalIsTheLimit() {
        #expect(RecognizerLimit.isReached(refused))
        #expect(!RecognizerLimit.isReached(NSError(domain: SFSpeechError.errorDomain, code: 1)))
        #expect(!RecognizerLimit.isReached(NSError(domain: NSCocoaErrorDomain, code: 16)))
        #expect(!RecognizerLimit.isReached(CancellationError()))
    }

    @Test func aRefusedListenIsAskedAgainUntilThereIsRoom() async throws {
        var asked = 0
        let heard = try await RecognizerLimit.waitingForRoom(pause: .milliseconds(1)) {
            asked += 1
            if asked < 3 { throw refused }
            return "real talk"
        }
        #expect(heard == "real talk" && asked == 3)
    }

    @Test func withoutRoomTheRefusalGoesUp() async {
        var asked = 0
        await #expect(throws: NSError.self) {
            try await RecognizerLimit.waitingForRoom(attempts: 4, pause: .milliseconds(1)) {
                asked += 1
                throw refused
            }
        }
        #expect(asked == 4)
    }

    @Test func anotherErrorIsNotAskedAgain() async {
        var asked = 0
        await #expect(throws: SpeechUnavailableReason.self) {
            try await RecognizerLimit.waitingForRoom(pause: .milliseconds(1)) {
                asked += 1
                throw SpeechUnavailableReason.noRecognition
            }
        }
        #expect(asked == 1)
    }

    @Test func aStopEndsTheWait() async {
        let waiting = Task {
            try await RecognizerLimit.waitingForRoom(pause: .seconds(60)) { throw refused }
        }
        waiting.cancel()
        await #expect(throws: CancellationError.self) { try await waiting.value }
    }
}
