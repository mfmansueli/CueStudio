//
//  TakeReviewPartsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The review of a video recorded in two parts never put together (`-uiTestPartsVideo`): every way into the editor goes to Before you
/// edit, where the parts become one video, never to one part alone; Share says why it waits.
@MainActor
final class TakeReviewPartsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testShareSaysToPutThePartsTogetherFirst() {
        let app = openReview()
        app.buttons["review.shareButton"].tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 10), "Share didn't open Before you edit")
        let toast = app.element("toast")
        XCTAssertTrue(toast.exists(within: 3), "Share said nothing")
        XCTAssertTrue(toast.label.contains("Put your parts together first"), toast.label)
    }

    /// Save with a draft of one part edited alone: "Unfinished edit" › Keep editing.
    func testKeepEditingOpensBeforeYouEdit() {
        let app = openReview(.draft)
        app.buttons["review.saveButton"].tap()
        let alert = app.alerts["Unfinished edit"]
        XCTAssertTrue(alert.exists(within: 5), "no Unfinished edit")
        alert.buttons["Keep editing"].tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 10), "Keep editing opened one part alone")
    }

    /// Save with a part's own edit missing a photo: "Missing media" › Open editor.
    func testOpenEditorOpensBeforeYouEdit() {
        let app = openReview(.missing)
        app.buttons["review.saveButton"].tap()
        let alert = app.alerts["Missing media"]
        XCTAssertTrue(alert.exists(within: 5), "no Missing media")
        alert.buttons["Open editor"].tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 10), "Open editor opened one part alone")
    }

    // MARK: - Helpers

    private enum Seed: String {
        case plain, draft, missing
    }

    private func openReview(_ seed: Seed = .plain) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestPartsVideo", seed.rawValue])
        CueApp.openTake(app)
        XCTAssertTrue(app.buttons["review.saveButton"].exists(within: 10), "no review")
        return app
    }
}
