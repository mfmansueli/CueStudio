//
//  AILocaleSupport.swift
//  Cue Studio
//

import Foundation

/// Whether a model writes a locale, as Private Cloud Compute answers it: a yes, a no, or no answer at all (offline, the lookup timed out). The
/// last is not a no: the language may well be written there, so the creator is told to try again in a moment, never that the model doesn't write
/// it; but nothing is sent there on a guess either.
nonisolated enum AILocaleSupport: Equatable, Sendable {
    case supported
    case unsupported
    /// The lookup failed or ran out of time: not known this time.
    case unknown
}
