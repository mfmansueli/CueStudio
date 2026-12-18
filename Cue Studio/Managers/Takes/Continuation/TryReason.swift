//
//  TryReason.swift
//  Cue Studio
//

import Foundation

/// Why a try stands for its part (`TakeParts`), in the order they count. Only what Cue knows without listening to the take again.
nonisolated enum TryReason: Equatable, Sendable {
    /// The creator's star.
    case picked
    /// It read on to the end of the part and a newer try stopped early, heard by Voice Following.
    case readToTheEnd
    case newest
}
