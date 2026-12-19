//
//  DockWaveStrength.swift
//  Cue Studio
//

import Foundation

/// How strongly the wave lights each button of the dock's first row (`DockWaveLight`), the three of the 1.0.3 board: how much the button
/// grows, how bright its rim, the light inside it and the halo round it at the peak. The owner chose Média (17/12/2026); `current` is the one
/// place to change it.
nonisolated enum DockWaveStrength: CaseIterable, Sendable {
    /// Almost only light: easy to miss.
    case subtle
    /// Seen from the corner of the eye without getting in the way of reading.
    case medium
    /// Too much for something that comes back.
    case strong

    static let current = DockWaveStrength.medium

    /// How much bigger the button is at the peak (0.06: 6%).
    var grow: Double {
        switch self {
        case .subtle: 0.03
        case .medium: 0.06
        case .strong: 0.10
        }
    }

    /// The rim's opacity at the peak.
    var rim: Double {
        switch self {
        case .subtle: 0.45
        case .medium: 0.75
        case .strong: 1
        }
    }

    /// The light inside the button at the peak.
    var fill: Double {
        switch self {
        case .subtle: 0.05
        case .medium: 0.10
        case .strong: 0.16
        }
    }

    /// The halo's two rings at the peak (0: none).
    var halo: Double {
        switch self {
        case .subtle: 0
        case .medium: 0.35
        case .strong: 0.6
        }
    }
}
