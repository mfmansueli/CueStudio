//
//  ProArrivalWatch.swift
//  Cue Studio
//

import Foundation

/// Whether a read of the App Store's entitlements is Pro arriving, to be welcomed outside the paywall (a code redeemed in Settings, Family
/// Sharing, a purchase finishing in the background): never the first read of a launch (a subscriber opening Cue only reads Pro), only a
/// free → Pro change after it, and a subscription (its original transaction) once a session, so two reads crossing can't welcome it twice.
nonisolated struct ProArrivalWatch: Equatable, Sendable {
    private var hasRead = false
    private var wasPro = false
    private var welcomed: Set<UInt64> = []

    /// - Parameter subscription: the subscription's original transaction id; nil where there is none to name (the billing grace period).
    /// - Returns: whether this read is Pro arriving.
    mutating func read(isPro: Bool, subscription: UInt64?) -> Bool {
        defer {
            hasRead = true
            wasPro = isPro
        }
        guard hasRead, isPro, !wasPro else { return false }
        guard let subscription else { return true }
        return welcomed.insert(subscription).inserted
    }
}
