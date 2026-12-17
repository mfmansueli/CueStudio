//
//  TakeReviewPartsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A video recorded in two parts never put together (`-uiTestPartsVideo`): every way into the editor goes to Before you edit, where the
/// parts become one video, never to one part alone. (Its review has no Save or Share while the parts are apart: only Edit video.)
@MainActor
final class TakeReviewPartsUITests: XCTestCase {
    private static let script = "3 morning habits that changed my life"

    override func setUp() {
        continueAfterFailure = false
    }

    func testEditVideoInTheReviewOpensBeforeYouEdit() {
        let app = openReview()
        app.buttons["review.editVideoButton"].tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 10), "Edit video opened one part alone")
    }

    /// A draft of a part edited alone (before the other was recorded) doesn't skip Before you edit.
    func testALoneDraftStillOpensBeforeYouEdit() {
        let app = openReview(.draft)
        app.buttons["review.editVideoButton"].tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 10), "the draft of one part opened alone")
    }

    /// The recorder with every part in: Done · Edit video · 2 parts opens the newest take's review with the editor asked for (launch
    /// action `.edit`), which goes to Before you edit too.
    func testDoneEditVideoInTheRecorderOpensBeforeYouEdit() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestPartsVideo", Seed.plain.rawValue, "-uiTestDemoCamera"])
        app.openScriptPage(titled: Self.script)
        app.buttons["detail.recordButton"].tap()
        let done = app.buttons["prompter.continuation.done"]
        XCTAssertTrue(done.waitForHittable(timeout: 10), "no Done · Edit video with every part in")
        done.tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 15), "Done · Edit video opened one part alone")
    }

    // MARK: - Helpers

    private enum Seed: String {
        case plain, draft
    }

    private func openReview(_ seed: Seed = .plain) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestPartsVideo", seed.rawValue])
        CueApp.openTake(app)
        XCTAssertTrue(app.buttons["review.editVideoButton"].exists(within: 10), "no review of the parts")
        return app
    }
}
