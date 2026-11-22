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

    func testTheSystemShareSheetEndsAndTheStepComesBackWithoutFreezingTheApp() {
        // The networks' sheet comes back once the share sheet has animated away: without animations SwiftUI never presents it again.
        let app = CueApp.launch(seeded: true, sampleVideo: true, animations: true)
        CueApp.openTake(app)
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10))
        share.tap()
        XCTAssertTrue(app.element("shareFlow.start").exists(within: 120))
        let ready = app.element("ready.sheet")
        let before = ready.frame
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.send"]))
        app.buttons["shareFlow.send"].tap()

        // The system share sheet: end it with a finished activity. Copy is iOS's own: the export counts, but it isn't TikTok, so the queue
        // goes back to TikTok's step ("Shared · TikTok still waits", `ShareHandoffResult.elsewhere`) instead of asking "Posted on TikTok?".
        let copy = app.cells["Copy"].firstMatch
        XCTAssertTrue(copy.exists(within: 30), "the system share sheet has Copy")
        copy.tap()

        XCTAssertTrue(app.element("shareFlow.step").exists(within: 15), "TikTok's step comes back")
        // The screen behind is the same size it was, and the app answers.
        XCTAssertEqual(ready.frame.width, before.width, accuracy: 1)
        XCTAssertTrue(app.buttons["shareFlow.send"].waitForHittable(timeout: 10))
    }
}
