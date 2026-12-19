//
//  JoinSoundMetricsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("JoinSoundMetrics")
struct JoinSoundMetricsTests {
    private func noise(_ count: Int, level: Float, seed: UInt64) -> [Float] {
        var state = seed
        return (0..<count).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (Float(state >> 40) / Float(1 << 24) * 2 - 1) * level
        }
    }

    @Test func aDipIsAHoleAndTheToneIsNot() {
        let rate = 48_000.0
        let a = noise(48_000, level: 0.01, seed: 1), b = noise(48_000, level: 0.01, seed: 2)
        let dipped = RoomTone.dipped(a, b, fade: Int(0.012 * rate))
        #expect(JoinSoundMetrics.measure(dipped, rate: rate, join: a.count).hole > 3)
        let tone = RoomTone.make(from: a, count: 24_000, rate: rate)
        let joined = RoomTone.join(a, b, toneA: tone, toneB: tone, gap: 19_000, fade: 1_440)
        #expect(JoinSoundMetrics.measure(joined, rate: rate, join: a.count).hole < 3)
    }

    @Test func aStepInTheRoomIsMeasured() {
        let joined = noise(48_000, level: 0.01, seed: 1) + noise(48_000, level: 0.04, seed: 2)
        #expect(abs(JoinSoundMetrics.measure(joined, rate: 48_000, join: 48_000).floorStep - 12) < 1.5)
    }

    @Test func aJumpInTheWaveIsAClick() {
        var wave = noise(96_000, level: 0.001, seed: 1)
        for index in 48_000..<96_000 { wave[index] += 0.3 }
        #expect(JoinSoundMetrics.measure(wave, rate: 48_000, join: 48_000).click > 3)
    }
}
