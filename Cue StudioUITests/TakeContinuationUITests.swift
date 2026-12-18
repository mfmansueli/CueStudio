//
//  TakeContinuationUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A script recorded in parts, with the stand-in camera (`-uiTestDemoCamera`) and the text scrolling Steady: a part stopped inside the script
/// keeps the camera, the next take waits where the last one stopped, the card over the controls says so (Redo this part, Back to the top), and
/// once every part is in, Done opens the video's edit.
@MainActor
final class TakeContinuationUITests: XCTestCase {
    /// A sample script with no takes yet.
    private static let script = "Oat & Co. · sponsored read"

    override func setUp() {
        continueAfterFailure = false
    }

    func testTheNextTakeGoesOnWhereTheLastOneStopped() throws {
        let app = openRecorder()
        XCTAssertFalse(app.element("prompter.continuation").exists, "the first take starts at the top and nothing is said")
        recordAPart(app)
        let line = app.staticTexts["prompter.continuation"]
        XCTAssertEqual(line.label, "Part 1 is in.")
        XCTAssertFalse(app.buttons["prompter.continuation.backToTheTop"].exists, "part 1 started at the top")
        XCTAssertTrue(app.element("prompter.partsStrip").exists)
        try ScreenFolder.save(app, "continuation_line")

        // Out of the recorder, the script's page goes on too.
        app.buttons["prompter.closeButton"].tap()
        let record = app.buttons["detail.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        XCTAssertEqual(record.label, "Continue")
        try ScreenFolder.save(app, "continuation_page")
        record.tap()
        XCTAssertTrue(line.exists(within: 10), "opened again, the recorder lost the place")
        recordAPart(app)
        XCTAssertEqual(line.label, "Part 2 is in.")

        let toTheTop = app.buttons["prompter.continuation.backToTheTop"]
        // 43.99999 is 44: the frame comes back through floating point.
        XCTAssertGreaterThanOrEqual(toTheTop.frame.height.rounded(), 44)
        toTheTop.tap()
        XCTAssertTrue(line.isGone(within: 5))
        XCTAssertFalse(toTheTop.exists)
    }

    /// During the first voyage, a part stopped inside the script keeps the camera, and its card's Watch opens the part's review, where the
    /// voyage goes on (no tip waits for a review that didn't open). Back, the camera and the card are still there.
    func testFirstVoyagePartOffersItsTake() throws {
        let app = openRecorder(extra: ["-uiTestVoyage"])
        recordAPart(app)
        let watch = app.buttons["prompter.continuation.watch"]
        XCTAssertTrue(watch.waitForHittable(timeout: 5), "the part's card offers its take")
        XCTAssertGreaterThanOrEqual(watch.frame.height.rounded(), 44)
        watch.tap()
        let back = app.buttons["review.backButton"]
        XCTAssertTrue(back.exists(within: 15), "Watch opened the part's review")
        back.tap()
        XCTAssertTrue(app.staticTexts["prompter.continuation"].exists(within: 10), "back on the camera, the card says where the next part starts")
    }

    /// Part 1, part 2, Redo this part, then the rest to the script's end, and Done · Edit video · 3 parts.
    func testPartsRedoAndDone() throws {
        let app = openRecorder()
        recordAPart(app)
        recordAPart(app)
        let line = app.staticTexts["prompter.continuation"]
        let redo = app.buttons["prompter.continuation.redo"]
        XCTAssertGreaterThanOrEqual(redo.frame.height.rounded(), 44)
        redo.tap()
        XCTAssertEqual(line.label, "From where this take started")
        recordAPart(app)
        XCTAssertEqual(line.label, "Part 2 redone. The first try stays in Takes.")
        try ScreenFolder.save(app, "continuation_redone")
        // The rest, to the script's end: that take opens its review, as a whole take does.
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        record.tap()
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        let back = app.buttons["review.backButton"]
        let deadline = Date().addingTimeInterval(150)
        while Date() < deadline, !back.exists {
            if stopAnyway.exists { stopAnyway.tap() }
            _ = back.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(back.waitForHittable(timeout: 10), "the last part never reached the script's end")
        back.tap()
        let done = app.buttons["prompter.continuation.done"]
        XCTAssertTrue(done.exists(within: 10), "nothing says every part is in")
        XCTAssertEqual(line.label, "All 3 parts are in.")
        try ScreenFolder.save(app, "continuation_done")
        done.tap()
        // The first time, Before you edit puts the parts in order (`PartsEditEntry`); its Edit video opens the editor on them.
        let edit = app.buttons["beforeYouEdit.edit"]
        XCTAssertTrue(edit.waitForHittable(timeout: 15), "Done didn't open Before you edit")
        edit.tap()
        XCTAssertTrue(app.buttons["edit.doneButton"].exists(within: 30), "Done didn't open the video's edit")
    }

    func testTurnedOffEveryTakeStartsAtTheTop() {
        let app = openRecorder(extra: ["-uiTestNoTakeContinuation"])
        recordAPart(app, opensReview: true)
        app.buttons["review.backButton"].tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        XCTAssertFalse(app.staticTexts["prompter.continuation"].exists(within: 2))
    }

    /// The recorder names the part it records in Cue's language, also when it isn't the iPhone's ("Teil 2", never "Part 2").
    func testThePartIsNamedInTheAppsLanguage() {
        let app = openRecorder(language: "de")
        recordAPart(app)
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        record.tap()
        let title = app.element("prompter.recordingTitle")
        XCTAssertTrue(title.exists(within: 15), "the take never started")
        XCTAssertTrue(title.label.contains("Teil 2"), title.label)
    }

    /// Pictures of the line over a white and a dark scene, in Arabic and at the largest text, with the hierarchy beside each for
    /// `tools/contrast/audit.py`. Opt in with `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`.
    func testPicturesOfTheLine() throws {
        let key = "CUE_FIDELITY_DIR"
        guard try ScreenFolder.folder(key) != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let looks: [(name: String, scene: String, language: String?, size: String?)] = [
            ("white", "FFFFFF", nil, nil),
            ("dark", "101010", nil, nil),
            ("pt", "8A7B6C", "pt", nil),
            ("ar", "FFFFFF", "ar", nil),
            ("de-largest", "FFFFFF", "de", "UICTContentSizeCategoryAccessibilityXXXL"),
        ]
        for look in looks {
            let app = openRecorder(extra: ["-uiTestCameraScene", look.scene], language: look.language, contentSize: look.size)
            recordAPart(app)
            XCTAssertTrue(app.staticTexts["prompter.continuation"].exists(within: 10), look.name)
            try ScreenFolder.save(app, "continuation_\(look.name)", in: key, hierarchy: true)
            app.terminate()
        }
    }

    // MARK: - Helpers

    private func openRecorder(extra: [String] = [], language: String? = nil, contentSize: String? = nil) -> XCUIApplication {
        let app = CueApp.launch(
            seeded: true, appLanguage: language, contentSize: contentSize, extraArguments: ["-uiTestDemoCamera"] + extra
        )
        app.openScriptPage(titled: Self.script)
        app.buttons["detail.recordButton"].tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        return app
    }

    /// A take long enough to pass a sentence, stopped before the script ends: the camera stays, the card says the part is in (with the
    /// switch off, its review opens).
    private func recordAPart(_ app: XCUIApplication, opensReview: Bool = false) {
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "the take never started")
        // Real time: the text has to scroll past a sentence, not to the end (the script, 48 words, scrolls by in about 16 s). Its second
        // sentence is a long one (23 words), read again from its start by the part after a take stopped inside it: 7 s reach its end, where
        // 5 s stopped 2 or 3 words short in a slow simulator and the part kept nothing.
        sleep(7)
        // While recording the controls fold away: a first tap brings them back.
        if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
        XCTAssertTrue(record.waitForHittable(timeout: 5))
        record.tap()
        // A take that stops inside the script is never asked to reach the network's length; one with the switch off is.
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if opensReview, stopAnyway.exists(within: 2) { stopAnyway.tap() }
        if opensReview {
            XCTAssertTrue(app.buttons["review.backButton"].waitForHittable(timeout: 20), "no review after the take")
        } else {
            XCTAssertTrue(app.staticTexts["prompter.continuation"].exists(within: 20), "the camera didn't stay after a part")
            XCTAssertFalse(app.buttons["review.backButton"].exists)
        }
    }
}
