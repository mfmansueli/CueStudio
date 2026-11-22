//
//  ShareReturnUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Coming back from the real system share sheet (no stand-in): the networks' sheet closes, the system sheet goes up, and when it ends "Posted on
/// TikTok?" comes up without the review behind it being left zoomed or the app stopping. The sheet is the system's: "Copy" ends it as a finished activity.
@MainActor
final class ShareReturnUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    func testTheSystemShareSheetEndsAndTheStepComesBackWithoutFreezingTheApp() {
        // The networks' sheet comes back once the share sheet has animated away: without animations SwiftUI never presents it again.
        let app = CueApp.launch(seeded: true, sampleVideo: true, animations: true)
        let tab = app.cueTabBar.buttons["Takes"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.' AND label CONTAINS '3 morning habits'")).firstMatch
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10))
        share.tap()
        XCTAssertTrue(element(app, "shareFlow.start").exists(within: 120))
        let ready = element(app, "ready.sheet")
        let before = ready.frame
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.send"]))
        app.buttons["shareFlow.send"].tap()

        // The system share sheet: end it with a finished activity. Copy is iOS's own: the export counts, but it isn't TikTok, so the queue
        // goes back to TikTok's step ("Shared · TikTok still waits", `ShareHandoffResult.elsewhere`) instead of asking "Posted on TikTok?".
        let copy = app.cells["Copy"].firstMatch
        XCTAssertTrue(copy.exists(within: 30), "the system share sheet has Copy")
        copy.tap()

        XCTAssertTrue(element(app, "shareFlow.step").exists(within: 15), "TikTok's step comes back")
        // The screen behind is the same size it was, and the app answers.
        XCTAssertEqual(ready.frame.width, before.width, accuracy: 1)
        XCTAssertTrue(app.buttons["shareFlow.send"].waitForHittable(timeout: 10))
    }
}

private extension XCUIElement {
    /// Waits for the element to exist and be hittable (so a frozen app fails here instead of passing).
    func waitForHittable(timeout: TimeInterval) -> Bool {
        return matches(NSPredicate(format: "exists == true AND hittable == true"), within: timeout)
    }
}
