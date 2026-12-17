//
//  ShareToUITests.swift
//  Cue StudioUITests
//

import XCTest

/// "Share to universe" (8.1) from a take's review: Ready to travel, the networks, the queue one network at a time, "Posted on…?", the send-off, and the
/// "Continue posting" card of a queue that was left. The system share sheet is a stand-in with Complete and Cancel (`-uiTestFakeShareSheet`).
@MainActor
final class ShareToUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Ready to travel and the networks

    func testShareToUniverseOpensReadyAndTheNetworksWithTheScriptsOneTicked() {
        let app = openShare()
        XCTAssertTrue(app.element("ready.sheet").exists)
        for network in ["tiktok", "reels", "shorts", "youtube", "linkedin"] {
            XCTAssertTrue(app.element("shareFlow.network.\(network)").exists, network)
        }
        XCTAssertTrue(app.element("shareFlow.network.tiktok").isSelected)
        XCTAssertFalse(app.element("shareFlow.network.reels").isSelected)
        XCTAssertTrue(app.buttons["shareFlow.start"].label.contains("Share to TikTok"))
        XCTAssertTrue(app.switches["shareFlow.saveToPhotos"].exists)
    }

    func testPickingNetworksChangesTheButtonAndNothingPickedAsksToPick() {
        let app = openShare()
        app.element("shareFlow.network.reels").tap()
        app.element("shareFlow.network.linkedin").tap()
        XCTAssertTrue(app.buttons["shareFlow.start"].label.contains("Share to 3 networks"))
        for network in ["reels", "linkedin", "tiktok"] { app.element("shareFlow.network.\(network)").tap() }
        XCTAssertTrue(app.buttons["shareFlow.start"].label.contains("Pick a network"))
        XCTAssertFalse(app.buttons["shareFlow.start"].isEnabled)
    }

    /// 4K export is Cue Pro (owner, 06/11/2026): without it, 4K asks with the system's alert; Keep 1080p stays, Go Pro opens the regular Pro.
    func testFourKIsProAndAsksWithoutIt() {
        let app = openShare(fourK: true)
        app.buttons["shareFlow.options"].tap()
        let quality = app.segmentedControls["share.quality"]
        XCTAssertTrue(quality.exists(within: 5))
        quality.buttons["4K · Pro"].tap()
        let alert = app.alerts["4K export is Cue Pro"]
        XCTAssertTrue(alert.exists(within: 5))
        XCTAssertTrue(alert.staticTexts["Without Pro, this video exports in 1080p. Your recording and edit stay as they are."].exists)
        alert.buttons["Keep 1080p"].tap()
        XCTAssertTrue(quality.buttons["1080p"].isSelected)
        XCTAssertFalse(quality.buttons["4K · Pro"].isSelected)
        quality.buttons["4K · Pro"].tap()
        XCTAssertTrue(alert.exists(within: 5))
        alert.buttons["Go Pro"].tap()
        XCTAssertTrue(app.buttons["paywall.closeButton"].exists(within: 8))
        // The regular Pro (its opening plays first), with "up to 4K" on its exports card.
        XCTAssertTrue(app.descendants(matching: .any)["paywall.highlight.exports"].firstMatch.exists(within: 8))
    }

    /// With Pro a 4K recording starts in 4K, and 1080p is one tap.
    func testFourKIsPickedOnPro() {
        let app = openShare(pro: true, fourK: true)
        app.buttons["shareFlow.options"].tap()
        let quality = app.segmentedControls["share.quality"]
        XCTAssertTrue(quality.exists(within: 5))
        XCTAssertTrue(quality.buttons["4K"].isSelected)
        quality.buttons["1080p"].tap()
        XCTAssertTrue(quality.buttons["1080p"].isSelected)
        quality.buttons["4K"].tap()
        XCTAssertTrue(quality.buttons["4K"].isSelected)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.buttons["paywall.closeButton"].exists)
    }

    /// A 1080p recording has no quality to pick: Export options show "1080p", with nothing about Pro.
    func testARecordingIn1080pShowsItsQualityWithNoChoice() {
        let app = openShare()
        app.buttons["shareFlow.options"].tap()
        let recorded = app.descendants(matching: .any)["share.qualityRecorded"]
        XCTAssertTrue(recorded.exists(within: 5))
        XCTAssertTrue(recorded.label.contains("1080p"))
        XCTAssertFalse(app.segmentedControls["share.quality"].exists)
    }

    /// D11: the options say the quality the file is made in, and Save reaches the same options from the review, without Share.
    func testOptionsNameTheQualityAndSaveReachesThemFromTheReview() {
        let app = openShare()
        XCTAssertTrue(app.buttons["shareFlow.options"].label.contains("Options · 1080p"))
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(app.buttons["ready.closeButton"].exists(within: 5))
        app.buttons["ready.closeButton"].tap()
        let line = app.buttons["review.exportOptions"]
        XCTAssertTrue(line.exists(within: 5))
        XCTAssertTrue(line.label.contains("1080p"))
        line.tap()
        let captions = app.switches["share.captionsToggle"]
        XCTAssertTrue(captions.exists(within: 5))
        XCTAssertTrue(app.element("share.qualityRecorded").exists)
        // Captions the editor doesn't show: for this export only, and said.
        if (captions.value as? String) == "0" {
            captions.switches.firstMatch.tap()
            XCTAssertTrue(app.element("share.outputDifference").exists(within: 5))
        }
    }

    /// Share to universe and Save video; no share icon in the corner (it read as the yellow button twice, owner 17/12/2026).
    func testClosingTheNetworksLeavesReadyWithItsTwoWaysOut() {
        let app = openShare()
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(app.buttons["ready.shareButton"].exists(within: 5))
        XCTAssertTrue(app.buttons["ready.saveButton"].exists)
        XCTAssertFalse(app.buttons["ready.shareIcon"].exists)
    }

    /// Other apps, the last row of the networks: the system share sheet over Ready to travel, and back on Ready once it is done, the video counted.
    func testOtherAppsOpensTheShareSheetAndComesBackToReady() {
        let app = openShare()
        let other = app.element("shareFlow.otherApps")
        app.scroll(to: other)
        XCTAssertTrue(other.label.contains("Other apps"), other.label)
        other.tap()
        let complete = app.buttons["debug.share.complete"]
        XCTAssertTrue(complete.exists(within: 10))
        XCTAssertFalse(app.element("shareFlow.start").exists, "the networks closed first")
        complete.tap()
        XCTAssertTrue(app.buttons["ready.shareButton"].exists(within: 5))
        XCTAssertTrue(complete.isGone(within: 5))
    }

    // MARK: - The queue

    func testTwoNetworksShowTheExplanationThenEachNetworksStep() {
        let app = openShare()
        app.element("shareFlow.network.reels").tap()
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.staticTexts["Posting to 2 networks"]))
        app.buttons["shareFlow.explainerStart"].tap()
        XCTAssertTrue(app.staticTexts["Post to TikTok"].exists(within: 5))
        XCTAssertEqual(app.element("shareFlow.position").label, "1 OF 2")
        XCTAssertTrue(app.buttons["shareFlow.send"].exists && app.buttons["shareFlow.editFirst"].exists && app.buttons["shareFlow.postLater"].exists)
        app.buttons["shareFlow.postLater"].tap()
        // Post later is a menu (a reminder or none): "No reminder" leaves the network for later, as the button did.
        XCTAssertTrue(app.buttons["shareFlow.noReminder"].exists(within: 5))
        app.buttons["shareFlow.noReminder"].tap()
        XCTAssertTrue(app.staticTexts["Post to Reels"].exists(within: 5))
        XCTAssertEqual(app.element("shareFlow.position").label, "2 OF 2")
    }

    func testPostingLaterOnEveryNetworkSavesAndTheReviewOffersToPostLater() {
        let app = openShare()
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.postLater"]))
        app.buttons["shareFlow.postLater"].tap()
        // Post later is a menu (a reminder or none): "No reminder" leaves the network for later, as the button did.
        XCTAssertTrue(app.buttons["shareFlow.noReminder"].exists(within: 5))
        app.buttons["shareFlow.noReminder"].tap()
        XCTAssertTrue(app.staticTexts["Saved · continue anytime"].exists(within: 5))
        app.buttons["ready.closeButton"].tap()
        XCTAssertTrue(app.buttons["review.postLater"].exists(within: 5))
        XCTAssertEqual(app.buttons["review.postLater"].label, "POST TO TIKTOK LATER")
    }

    /// TikTok left for later, the queue paused on Reels with ✕: "POST TO TIKTOK LATER" on the review opens TikTok, not the paused Reels (an
    /// iPhone 15 Pro, 21/11/2026).
    func testPostToANetworkLaterOpensThatNetworkNotThePausedOne() {
        let app = openShare()
        app.element("shareFlow.network.reels").tap()
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.explainerStart"]))
        app.buttons["shareFlow.explainerStart"].tap()
        XCTAssertTrue(app.buttons["shareFlow.postLater"].exists(within: 5))
        app.buttons["shareFlow.postLater"].tap()
        XCTAssertTrue(app.buttons["shareFlow.noReminder"].exists(within: 5))
        app.buttons["shareFlow.noReminder"].tap()
        XCTAssertTrue(app.staticTexts["Post to Reels"].exists(within: 5))
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(app.staticTexts["Saved · continue anytime"].exists(within: 5))
        app.buttons["ready.closeButton"].tap()
        XCTAssertTrue(app.buttons["review.postLater"].exists(within: 5))
        app.buttons["review.postLater"].tap()
        XCTAssertTrue(app.staticTexts["Post to TikTok"].exists(within: 10))
    }

    func testPostLaterCanRemindTheCreatorTomorrow() {
        let app = openShare()
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.postLater"]))
        app.buttons["shareFlow.postLater"].tap()
        let tomorrow = app.buttons["shareFlow.remindTomorrow"]
        XCTAssertTrue(tomorrow.exists(within: 5))
        XCTAssertTrue(app.buttons["shareFlow.remindPick"].exists && app.buttons["shareFlow.noReminder"].exists)
        tomorrow.tap()
        XCTAssertTrue(app.buttons["ready.closeButton"].exists(within: 5))
        app.buttons["ready.closeButton"].tap()
        XCTAssertTrue(app.buttons["review.postLater"].exists(within: 5), "The network still waits for later")
        app.buttons["review.backButton"].tap()
        // The reminder is listed in Settings › Notifications, for that network.
        app.cueTabs["Settings"].tap()
        let notifications = app.descendants(matching: .any)["settings.notifications"].firstMatch
        app.scroll(to: notifications)
        notifications.tap()
        let reminder = app.descendants(matching: .any)["notifications.reminder"].firstMatch
        XCTAssertTrue(reminder.exists(within: 5))
        XCTAssertTrue(reminder.label.contains("Post on TikTok"), reminder.label)
    }

    func testNotYetKeepsTheNetworkAndYesSendsItOff() {
        let app = openShare(animations: true)
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.send"]))
        app.buttons["shareFlow.send"].tap()
        XCTAssertTrue(app.buttons["debug.share.complete"].exists(within: 10))
        app.buttons["debug.share.complete"].tap()
        XCTAssertTrue(app.staticTexts["Posted on TikTok?"].exists(within: 10))
        XCTAssertTrue(app.staticTexts["Welcome back. Cue lights its planet once it’s live."].exists)
        app.buttons["shareFlow.notYet"].tap()
        XCTAssertTrue(app.buttons["shareFlow.send"].exists(within: 5), "back to the step: it can be sent again")
        app.buttons["shareFlow.send"].tap()
        // Each step waits for its screen: a tap that comes early lands on the step under it (Post later is a menu there).
        XCTAssertTrue(app.buttons["debug.share.complete"].exists(within: 10))
        app.buttons["debug.share.complete"].tap()
        XCTAssertTrue(app.buttons["shareFlow.live"].exists(within: 10))
        app.buttons["shareFlow.live"].tap()
        XCTAssertTrue(app.element("sendoff.sheet").exists(within: 20))
        XCTAssertEqual(app.element("sendoff.headline").label, "SHARED TO TIKTOK")
    }

    func testACancelledShareSheetGoesBackToTheStep() {
        let app = openShare(animations: true)
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.send"]), "No Send after the export")
        app.buttons["shareFlow.send"].tap()
        // Real animations here: the share sheet slides up and away at the system's own pace, slower on a busy Mac.
        XCTAssertTrue(app.buttons["debug.share.cancel"].exists(within: 20), "The share sheet didn't open")
        app.buttons["debug.share.cancel"].tap()
        XCTAssertTrue(app.buttons["shareFlow.send"].exists(within: 20), "Cancelling didn't come back to the step")
        XCTAssertFalse(app.staticTexts["Posted on TikTok?"].exists)
    }

    /// Instagram's extension opens Instagram and never finishes: as the creator comes back, the sheet closes itself and Cue asks.
    func testComingBackFromAnAppTheSheetOpenedAsksWhetherItWentLive() {
        let app = openShare(animations: true)
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.send"]), "No Send after the export")
        app.buttons["shareFlow.send"].tap()
        XCTAssertTrue(app.buttons["debug.share.wentToApp"].exists(within: 20), "The share sheet didn't open")
        app.buttons["debug.share.wentToApp"].tap()
        XCTAssertTrue(app.staticTexts["Posted on TikTok?"].exists(within: 20))
    }

    /// The camera's own review: TikTok left by going into its app (nothing proves the video arrived), "Yes, it's live", then the send-off's
    /// universe link goes to Profile, never back to the camera for another take.
    func testTheSendOffsUniverseLinkFromTheCamerasReviewOpensProfile() {
        let app = recordFirstTake(animations: true)
        app.buttons["review.shareButton"].tap()
        let tiktok = app.element("shareFlow.network.tiktok")
        XCTAssertTrue(tiktok.exists(within: 120))
        tiktok.waitUntilStill()
        if !tiktok.isSelected { tiktok.tap() }
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.send"]))
        app.buttons["shareFlow.send"].tap()
        XCTAssertTrue(app.buttons["debug.share.wentToApp"].exists(within: 20), "The share sheet didn't open")
        app.buttons["debug.share.wentToApp"].tap()
        XCTAssertTrue(app.buttons["shareFlow.live"].exists(within: 20))
        app.buttons["shareFlow.live"].tap()
        let link = app.element("sendoff.universeLink")
        XCTAssertTrue(link.exists(within: 20), "the send-off")
        link.waitUntilStill()
        link.tap()
        XCTAssertTrue(app.element("profile.universeLink").waitForHittable(timeout: 15), "Profile, with the universe")
        XCTAssertFalse(app.buttons["prompter.recordButton"].exists, "the camera came back")
    }

    // MARK: - Continue posting

    func testALeftQueueShowsTheCardOnScriptsAndTakesAndTheCrossLeavesItForLater() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestShareQueue"])
        let card = app.element("continuePosting.card")
        XCTAssertTrue(card.exists(within: 15))
        XCTAssertTrue(app.staticTexts["CONTINUE POSTING · 1 OF 2"].exists)
        app.cueTabs["Takes"].tap()
        XCTAssertTrue(app.element("continuePosting.card").exists(within: 5))
        app.element("continuePosting.close").tap()
        XCTAssertTrue(app.staticTexts["Saved · post when you’re ready"].exists(within: 5))
        XCTAssertFalse(app.element("continuePosting.card").exists)
    }

    func testContinueOpensTheReviewAtTheNetworksStep() {
        let app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: ["-uiTestShareQueue"])
        XCTAssertTrue(app.element("continuePosting.card").exists(within: 15))
        app.element("continuePosting.continue").tap()
        XCTAssertTrue(app.staticTexts["Post to TikTok"].exists(within: 60))
        XCTAssertEqual(app.element("shareFlow.position").label, "1 OF 2")
    }

    // MARK: - Helpers

    /// A take's review, "Share to universe" tapped: Ready to travel with the networks over it. A test that ends the share sheet asks for
    /// `animations`: the networks' sheet only comes back after the share sheet has animated away (`ShareFlow.settle`); without
    /// animations SwiftUI never presents it again.
    private func openShare(animations: Bool = false, pro: Bool = false, fourK: Bool = false) -> XCUIApplication {
        let app = CueApp.launch(
            seeded: true, pro: pro, sampleVideo: true, animations: animations,
            extraArguments: ["-uiTestFakeShareSheet"] + (fourK ? ["-uiTestFourKTakes"] : [])
        )
        CueApp.openTake(app)
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10))
        share.tap()
        let start = app.element("shareFlow.start")
        XCTAssertTrue(start.exists(within: 120))
        // With real animations the button exists while its sheet is still moving into place.
        start.waitUntilStill()
        XCTAssertTrue(start.isHittable, "Share is not reachable after the sheet settles")
        return app
    }
}
