//
//  BackgroundWatchTests.swift
//  Cue StudioTests
//

import Testing
import UIKit
@testable import Cue_Studio

/// Whether Cue was off the screen during a call: it left meanwhile, or the call began while it was away.
@MainActor
@Suite("BackgroundWatch")
struct BackgroundWatchTests {
    @Test func leavingTheScreenIsRememberedAfterComingBack() {
        let center = NotificationCenter()
        let watch = BackgroundWatch(center: center, isAway: false)
        #expect(!watch.leftScreen)
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        #expect(watch.leftScreen)
    }

    @Test func aCallBegunWhileAwayCounts() {
        #expect(BackgroundWatch(center: NotificationCenter(), isAway: true).leftScreen)
    }
}
