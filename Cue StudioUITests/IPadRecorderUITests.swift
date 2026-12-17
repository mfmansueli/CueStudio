//
//  IPadRecorderUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The recorder, the take's review and the editor on a screen that turns (iPad audit, 23/11/2026), with a stand-in camera
/// (`-uiTestDemoCamera`; the Simulator has none) and a blue scene where its picture goes (`-uiTestCameraScene`).
///
/// - A take keeps the screen it started on: turning the iPad mid-take leaves the recorder as it was, and once the take stops the
///   interface follows the iPad again (CAM-4).
/// - `testPictures` saves the recorder (Selfie in the four orientations, Selfie recording, Studio), the review of a take and the
///   editor, upright and (on the iPad) turned, with each hierarchy, under `TEST_RUNNER_CUE_FIDELITY_DIR`: the before and after of the
///   audit's fixes, and the proof that the iPhone's screens didn't change.
@MainActor
final class IPadRecorderUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// CAM-4: the take's file keeps the orientation it started in, so the recorder does too. Turned mid-take, the window keeps its
    /// size and the text window its place; stopped, the interface turns with the iPad.
    func testTurningTheIPadMidTakeKeepsTheRecorder() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("The iPhone's recorder is upright only") }
        uprightAfterwards()
        let app = launchRecorder()
        let window = app.windows.firstMatch
        let upright = window.frame.size
        try requireFullScreen(upright)
        XCTAssertGreaterThan(upright.height, upright.width, "the recorder starts upright")
        let text = app.element("prompter.text")
        XCTAssertTrue(text.exists(within: 5))

        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 12), "the take started")
        // Recording narrows the box a little (`ReadingLayout.recordingInset`): it is measured once the take runs.
        sleep(1)
        let textFrame = text.frame
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCTAssertEqual(window.frame.size, upright, "the recorder turned with the iPad mid-take")
        XCTAssertEqual(text.frame, textFrame, "the text window moved mid-take")

        // Upright again to stop (XCUITest taps by the device's orientation, not the held interface's), then turned once the take is in.
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        app.buttons["prompter.recordButton"].tap()
        // Short of TikTok's minute, the Stop asks first.
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if stopAnyway.exists(within: 3) { stopAnyway.tap() }
        app.openReviewOfTheNewTake()
        XCTAssertTrue(app.buttons["review.editButton"].exists(within: 20), "the review opened")
        XCUIDevice.shared.orientation = .landscapeLeft
        let turned = waitUntil(8) { window.frame.width > window.frame.height }
        XCTAssertTrue(turned, "the interface stayed upright after the take")
    }

    /// The countdown holds the screen too (the take starts in the orientation it counted in); the red button then cancels it, and the
    /// interface follows the iPad again.
    func testTheCountdownHoldsTheScreenUntilItIsCancelled() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("The iPhone's recorder is upright only") }
        uprightAfterwards()
        let app = launchRecorder()
        let window = app.windows.firstMatch
        let upright = window.frame.size
        try requireFullScreen(upright)
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.countdown").exists(within: 3), "the countdown started")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
        XCTAssertEqual(window.frame.size, upright, "the recorder turned during the countdown")
        app.buttons["prompter.recordButton"].tap()
        let turned = waitUntil(8) { window.frame.width > window.frame.height }
        XCTAssertTrue(turned, "the interface stayed upright once the countdown was cancelled")
    }

    /// Before and after pictures (opt-in): upright on every device; on the iPad the recorder in all four orientations (SYS-2, CAM-1),
    /// and the review and the editor turned too (REV-1, ED-1).
    func testPictures() throws {
        guard ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        uprightAfterwards()
        let app = launchRecorder()
        try shot(app, "p1_selfie")
        if isPad {
            let turns: [(UIDeviceOrientation, String)] = [(.portraitUpsideDown, "u1_selfie"), (.landscapeLeft, "l1_selfie"), (.landscapeRight, "r1_selfie")]
            for (orientation, name) in turns {
                XCUIDevice.shared.orientation = orientation
                try shot(app, name, settle: 3)
            }
            XCUIDevice.shared.orientation = .portrait
            sleep(2)
        }
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 12))
        sleep(2)
        try shot(app, "p2_selfie-recording")
        app.buttons["prompter.recordButton"].tap()
        app.openReviewOfTheNewTake()
        let edit = app.buttons["review.editButton"]
        XCTAssertTrue(edit.exists(within: 20))
        try shot(app, "p3_review", settle: 3)
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            try shot(app, "l3_review", settle: 3)
            XCUIDevice.shared.orientation = .portrait
            sleep(2)
        }
        edit.tap()
        EditorApp.waitUntilReady(app)
        try shot(app, "p5_editor", settle: 2)
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            try shot(app, "l5_editor", settle: 3)
            XCUIDevice.shared.orientation = .portrait
        }
        app.terminate()

        let studio = launchRecorder()
        let mode = studio.segmentedControls["prompter.mode"].buttons["Studio"]
        XCTAssertTrue(mode.exists(within: 5))
        mode.tap()
        try shot(studio, "p4_studio")
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            try shot(studio, "l4_studio", settle: 3)
        }
    }

    // MARK: - Helpers

    /// iPadOS locks the orientation only for an app that fills the screen: with Windowed Apps on (Settings › Multitasking), the
    /// recorder is a window and turns freely, by design.
    private func requireFullScreen(_ size: CGSize) throws {
        let screen = XCUIScreen.main.screenshot().image.size
        let fills = abs(max(size.width, size.height) - max(screen.width, screen.height)) < 1
            && abs(min(size.width, size.height) - min(screen.width, screen.height)) < 1
        guard fills else { throw XCTSkip("The app is a window (Windowed Apps): iPadOS doesn't lock a window's orientation") }
    }

    private func uprightAfterwards() {
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
    }

    /// The recorder on the first sample script, with its default three-second countdown.
    private func launchRecorder() -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera", "-uiTestCameraScene", "3366CC"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String, settle: UInt32 = 2) throws {
        try ScreenFolder.save(app, name, in: "CUE_FIDELITY_DIR", settle: settle, hierarchy: true)
    }
}
