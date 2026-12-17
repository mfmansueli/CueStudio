//
//  TakeContinuationUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A script recorded in parts, with the stand-in camera (`-uiTestDemoCamera`) and the text scrolling Steady: the next take waits where the
/// last one stopped, the line over the controls says so, and Back to the top undoes it.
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
        app.buttons["review.backButton"].tap()
        let line = app.staticTexts["prompter.continuation"]
        XCTAssertTrue(line.exists(within: 10), "nothing says where the next take starts")
        XCTAssertEqual(line.label, "Picking up where you stopped")
        try ScreenFolder.save(app, "continuation_line")

        // Out of the recorder, the script's page goes on too.
        app.buttons["prompter.closeButton"].tap()
        let record = app.buttons["detail.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        XCTAssertEqual(record.label, "Continue")
        try ScreenFolder.save(app, "continuation_page")
        record.tap()
        XCTAssertTrue(line.exists(within: 10), "opened again, the recorder lost the place")

        let toTheTop = app.buttons["prompter.continuation.backToTheTop"]
        // 43.99999 is 44: the frame comes back through floating point.
        XCTAssertGreaterThanOrEqual(toTheTop.frame.height.rounded(), 44)
        toTheTop.tap()
        XCTAssertTrue(line.isGone(within: 5))
        XCTAssertFalse(toTheTop.exists)
    }

    func testRetakeStartsWhereThatTakeDid() {
        let app = openRecorder()
        recordAPart(app)
        app.buttons["review.backButton"].tap()
        XCTAssertTrue(app.staticTexts["prompter.continuation"].exists(within: 10))
        recordAPart(app)
        app.buttons["review.retakeButton"].tap()
        let line = app.staticTexts["prompter.continuation"]
        XCTAssertTrue(line.exists(within: 10))
        XCTAssertEqual(line.label, "From where this take started")
    }

    func testTurnedOffEveryTakeStartsAtTheTop() {
        let app = openRecorder(extra: ["-uiTestNoTakeContinuation"])
        recordAPart(app)
        app.buttons["review.backButton"].tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        XCTAssertFalse(app.staticTexts["prompter.continuation"].exists(within: 2))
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
            app.buttons["review.backButton"].tap()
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

    /// A take long enough to pass a sentence, stopped before the script ends; its review is open after it.
    private func recordAPart(_ app: XCUIApplication) {
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "the take never started")
        // Real time: the text has to scroll past a sentence.
        sleep(7)
        record.tap()
        // The whole script for TikTok is asked to reach a minute; a part isn't.
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if stopAnyway.exists(within: 2) { stopAnyway.tap() }
        XCTAssertTrue(app.buttons["review.backButton"].waitForHittable(timeout: 20), "no review after the take")
    }
}
