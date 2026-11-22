//
//  FreeExportsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The free exports running out (09): the line under Share counts them down, and with none left Share, Save and the share icon ask "Your video
/// is ready" before anything else; "Not now" keeps the take ready, "Export with Cue Pro" goes to the calm Pro.
@MainActor
final class FreeExportsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func openTake(_ app: XCUIApplication) {
        let tab = app.cueTabBar.buttons["Takes"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.' AND label CONTAINS '3 morning habits'")).firstMatch
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        XCTAssertTrue(element(app, "review.exportNotice").exists(within: 5))
    }

    func testTheLineUnderShareCountsDownAndTurnsToTheLastOne() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "2"])
        openTake(app)
        XCTAssertTrue(element(app, "review.exportNotice").label.contains("2 OF 3 FREE EXPORTS LEFT"))
        XCTAssertTrue(app.buttons["review.goPro"].exists)
        app.terminate()

        let last = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "1"])
        openTake(last)
        XCTAssertTrue(element(last, "review.exportNotice").label.contains("LAST FREE EXPORT"))
    }

    func testProSaysUnlimitedAndHasNoGoPro() {
        let app = CueApp.launch(seeded: true, pro: true)
        openTake(app)
        XCTAssertTrue(element(app, "review.exportNotice").label.contains("PRO · UNLIMITED EXPORTS"))
        XCTAssertFalse(app.buttons["review.goPro"].exists)
    }

    func testWithNoneLeftSaveAsksYourVideoIsReadyAndNotNowKeepsTheTakeReady() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "0"])
        openTake(app)
        XCTAssertTrue(element(app, "review.exportNotice").label.contains("0 OF 3 FREE EXPORTS LEFT"))
        app.buttons["review.saveButton"].tap()
        let notNow = app.buttons["exportReady.notNow"]
        XCTAssertTrue(notNow.exists(within: 5))
        XCTAssertTrue(app.buttons["exportReady.pro"].exists)
        notNow.tap()
        // First: a toast stays 2.4 s, and the queries below each take a moment of their own.
        XCTAssertTrue(EditorApp.toastSays(app, "export with Pro anytime", timeout: 5))
        XCTAssertTrue(element(app, "review.exportNotice").exists(within: 5))
        XCTAssertTrue(element(app, "review.exportNotice").label.contains("READY · EXPORT WITH PRO"))
    }

    func testExportWithProFromTheSheetOpensTheCalmPro() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "0"])
        openTake(app)
        app.buttons["review.saveButton"].tap()
        let pro = app.buttons["exportReady.pro"]
        XCTAssertTrue(pro.exists(within: 5))
        pro.tap()
        XCTAssertTrue(app.buttons["paywall.closeButton"].exists(within: 8))
        XCTAssertTrue(app.staticTexts["YOUR VIDEO IS READY"].exists)
        XCTAssertTrue(app.staticTexts["Keep sharing your universe."].exists)
    }

    /// The calm Pro keeps the plans and Restore, Terms and Privacy (the published policy, a link that leaves the app, so it isn't tapped).
    func testTheCalmProOffersThePlansAndTheSmallPrint() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "0"])
        openTake(app)
        app.buttons["review.saveButton"].tap()
        app.buttons["exportReady.pro"].tap()
        XCTAssertTrue(app.buttons["paywall.buyButton"].exists(within: 8))
        XCTAssertTrue(app.buttons["paywall.plan.annual"].exists && app.buttons["paywall.plan.monthly"].exists)
        XCTAssertTrue(app.buttons["Restore"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["paywall.privacyLink"].firstMatch.exists, "The paywall has no link to the privacy policy")
    }

    /// Restore with nothing to restore says so over the paywall ("No purchases to restore", or the App Store's own error), never nothing:
    /// the app's toast hosts are under the full-screen paywall.
    func testRestoreSaysWhatHappenedOverThePaywall() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "0"])
        openTake(app)
        app.buttons["review.saveButton"].tap()
        app.buttons["exportReady.pro"].tap()
        let restore = app.buttons["paywall.restore"]
        XCTAssertTrue(restore.waitForHittable(timeout: 8))
        restore.tap()
        // The App Store asks for the Apple Account first (a system alert): cancelling it is no failure, what StoreKit has is read anyway.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if let cancel = [app.alerts.buttons["Cancel"], springboard.alerts.buttons["Cancel"]].first(where: \.exists) {
                cancel.tap()
                break
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        let toast = app.descendants(matching: .any)["toast"].firstMatch
        XCTAssertTrue(toast.waitForHittable(timeout: 30), "Restore showed no message over the paywall")
        XCTAssertTrue(app.buttons["paywall.buyButton"].exists, "Nothing was restored: the paywall stays")
    }
}
