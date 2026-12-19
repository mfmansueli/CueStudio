//
//  PauseFinderTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("PauseFinder")
struct PauseFinderTests {
    /// Levels every 20 ms: `speech` seconds at -20 dBFS, then `quiet` at -60, alternating.
    private func levels(_ pattern: [(loud: Bool, seconds: Double)]) -> [Float] {
        pattern.flatMap { part in Array(repeating: part.loud ? Float(-20) : -60, count: Int(part.seconds / PauseFinder.interval)) }
    }

    @Test func findsPausesBetweenSpeechOnly() {
        let found = PauseFinder.pauses(levels: levels([(false, 1), (true, 2), (false, 0.6), (true, 2), (false, 0.2), (true, 1), (false, 1)]))
        #expect(found.count == 1)
        #expect(abs((found.first?.start ?? 0) - 3) < 0.03)
        #expect(abs((found.first?.duration ?? 0) - 0.6) < 0.03)
    }

    @Test func aBlipDoesNotSplitAPause() {
        let found = PauseFinder.pauses(levels: levels([(true, 2), (false, 0.4), (true, 0.04), (false, 0.4), (true, 2)]))
        #expect(found.count == 1)
        #expect(abs((found.first?.duration ?? 0) - 0.84) < 0.03)
    }
}
