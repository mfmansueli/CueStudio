//
//  RoomToneTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("RoomTone")
struct RoomToneTests {
    private func noise(_ count: Int, level: Float, seed: UInt64) -> [Float] {
        var state = seed
        return (0..<count).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (Float(state >> 40) / Float(1 << 24) * 2 - 1) * level
        }
    }

    @Test func theToneKeepsTheRoomsLevel() {
        let silence = noise(24_000, level: 0.01, seed: 3)
        let tone = RoomTone.make(from: silence, count: 48_000, rate: 48_000)
        let room = JoinSoundMetrics.floor(silence, from: 0, to: silence.count, rate: 48_000)
        let made = JoinSoundMetrics.floor(tone, from: 0, to: tone.count, rate: 48_000)
        #expect(tone.count == 48_000)
        #expect(abs(room - made) < 1.5)
    }

    @Test func aJoinIsAsLongAsItsParts() {
        let a = noise(10_000, level: 0.01, seed: 1), b = noise(12_000, level: 0.01, seed: 2)
        let tone = RoomTone.make(from: a, count: 6_000, rate: 48_000)
        #expect(RoomTone.join(a, b, toneA: tone, toneB: tone, gap: 3_000, fade: 1_440).count == 25_000)
        #expect(RoomTone.dipped(a, b, fade: 576).count == 22_000)
    }
}
