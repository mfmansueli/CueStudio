//
//  SeededGenerator.swift
//  Cue StudioTests
//

import Foundation

/// The same "random" numbers on every run (SplitMix64), so a test that draws noise, errors or edits fails the same way when it
/// is run again. Never the system generator in a test: a failure it draws once may not come back.
nonisolated struct SeededGenerator: RandomNumberGenerator, Sendable {
    private static let golden: UInt64 = 0x9E37_79B9_7F4A_7C15

    private(set) var state: UInt64

    /// Starts from this exact state: the first number is drawn after one step from it.
    init(state: UInt64) {
        self.state = state
    }

    /// Starts one step past the seed, so seed 0 doesn't begin at state 0.
    init(seed: UInt64) {
        self.init(state: seed &+ Self.golden)
    }

    mutating func next() -> UInt64 {
        state &+= Self.golden
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
