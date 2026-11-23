//
//  ActivityEndingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// The share sheet's ending, told once: its own word, or the creator coming back from an app it opened (Instagram's extension never finishes).
@MainActor
@Suite("Share sheet ending")
struct ActivityEndingTests {
    private let center = NotificationCenter()

    private func make(closesOnReturn: Bool, wait: @escaping (Duration) async -> Void = { _ in }) -> (ActivityEnding, () -> [ActivityResult]) {
        let ending = ActivityEnding(center: center, wait: wait)
        var results: [ActivityResult] = []
        ending.onFinish = { results.append($0) }
        ending.watch(closesOnReturn: closesOnReturn)
        return (ending, { results })
    }

    private func leaveCue(_ ending: ActivityEnding) async {
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        await Wait.until { ending.leftCue }
    }

    @Test func onlyTheFirstEndingIsTold() {
        let (ending, results) = make(closesOnReturn: false)
        ending.finish(activityType: "com.zhiliaoapp.musically.share", completed: true, error: nil)
        ending.finish(activityType: nil, completed: false, error: nil)
        #expect(results() == [.completed(activityType: "com.zhiliaoapp.musically.share")])
    }

    /// The creator went into Instagram from its extension, came back and closed the extension: not a plain cancel.
    @Test func dismissedAfterLeavingCueIsAnAppTheSheetOpened() async {
        let (ending, results) = make(closesOnReturn: false)
        await leaveCue(ending)
        ending.finish(activityType: "com.burbn.instagram.shareextension", completed: false, error: nil)
        #expect(results() == [.wentToAnotherApp(activityType: "com.burbn.instagram.shareextension")])
    }

    @Test func comingBackEndsASheetThatClosesOnReturn() async {
        let (ending, results) = make(closesOnReturn: true)
        await leaveCue(ending)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        await Wait.until { !results().isEmpty }
        #expect(results() == [.wentToAnotherApp(activityType: nil)])
        // The sheet's own word, as it is taken away, isn't told again.
        ending.finish(activityType: nil, completed: false, error: nil)
        #expect(results().count == 1)
    }

    /// An extension that finishes as its app hands back is heard: its delivery counts.
    @Test func theSheetsOwnWordInTheGraceWins() async {
        var ending: ActivityEnding?
        let (made, results) = make(closesOnReturn: true) { _ in
            ending?.finish(activityType: "com.zhiliaoapp.musically.share", completed: true, error: nil)
        }
        ending = made
        await leaveCue(made)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        await Wait.until { !results().isEmpty }
        #expect(results() == [.completed(activityType: "com.zhiliaoapp.musically.share")])
    }

    /// A sheet that doesn't close on return (LinkedIn's extension writes the post inside it) stays up: the creator may be halfway through.
    @Test func comingBackLeavesOtherSheetsUp() async {
        let (ending, results) = make(closesOnReturn: false)
        await leaveCue(ending)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(results().isEmpty)
    }

    /// Control Center or a notification makes Cue inactive, not background: the sheet stays up.
    @Test func becomingActiveWithoutHavingLeftChangesNothing() async {
        let (_, results) = make(closesOnReturn: true)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(results().isEmpty)
    }
}
