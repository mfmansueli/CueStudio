//
//  ProArrivalWatchTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// When Pro is welcomed outside the paywall: a subscription that starts while Cue runs, once; never one Cue only reads at launch.
@Suite("ProArrivalWatch")
struct ProArrivalWatchTests {
    /// Each read in turn, and whether it was Pro arriving.
    private func arrivals(_ reads: [(isPro: Bool, subscription: UInt64?)]) -> [Bool] {
        var watch = ProArrivalWatch()
        return reads.map { watch.read(isPro: $0.isPro, subscription: $0.subscription) }
    }

    /// The second read: Pro read again on the way back to the front.
    @Test func aSubscriberOpeningCueIsNotWelcomed() {
        #expect(arrivals([(true, 7), (true, 7)]) == [false, false])
    }

    @Test func proStartingAfterLaunchIsWelcomedOnce() {
        #expect(arrivals([(false, nil), (true, 7), (true, 7)]) == [false, true, false])
    }

    /// Two reads crossing (a stale one saying free in between) don't welcome the same subscription twice.
    @Test func theSameSubscriptionIsNeverWelcomedTwice() {
        #expect(arrivals([(false, nil), (true, 7), (false, nil), (true, 7)]) == [false, true, false, false])
    }

    /// A subscription that lapsed while Cue ran and a new one bought: the new one is welcomed.
    @Test func aNewSubscriptionAfterALapseIsWelcomed() {
        #expect(arrivals([(true, 7), (false, nil), (true, 9)]) == [false, false, true])
    }

    /// Pro with no subscription to name (Apple's billing grace period) after free is welcomed.
    @Test func proWithoutASubscriptionIdAfterFreeIsWelcomed() {
        #expect(arrivals([(false, nil), (true, nil)]) == [false, true])
    }
}
