//
//  PartsContrastCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// Pictures of 1.0.4's new surfaces and of the review's badges in German and Turkish, with the hierarchy beside each for
/// `tools/contrast/audit.py`: over the camera on a white scene, its worst case (`-uiTestCameraScene FFFFFF`). Opt in with
/// `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`; nothing is asserted beyond each surface opening.
@MainActor
final class PartsContrastCaptureTests: XCTestCase {
    private static let key = "CUE_FIDELITY_DIR"
    private static let script = "Oat & Co. · sponsored read"

    override func setUp() {
        continueAfterFailure = false
    }

    /// A part stopped inside the script: its line and the parts strip, the ⤒ menu, and another network's toast.
    func testTheRecordersPartsOverAWhiteScene() throws {
        try requireFolder()
        let app = openRecorder()
        recordAPart(app)
        try shot(app, "n01_parts-line")
        // The sheet's ⤒ (the compact row has one too, hidden while the whole sheet shows).
        let menu = app.buttons.matching(identifier: "prompter.topMenu").element(boundBy: 0)
        XCTAssertTrue(menu.exists(within: 5), "no ⤒ menu once the video has a take")
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["prompter.newVideo"].exists(within: 5))
        try shot(app, "n02_top-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["prompter.newVideo"].isGone(within: 5))
        app.buttons["prompter.aspectButton"].tap()
        let youtube = app.buttons["destination.youtube"]
        XCTAssertTrue(youtube.exists(within: 5))
        youtube.tap()
        XCTAssertTrue(app.element("toast").exists(within: 5), "no toast for another network")
        try shot(app, "n03_toast-own-video")
    }

    /// The Selfie bar over a dark scene, the other end from a white wall: at rest, then recording (the take's title).
    func testTheTopBarOverADarkScene() throws {
        try requireFolder()
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera", "-uiTestCameraScene", "101010"])
        let row = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(row.exists(within: 15))
        row.tap()
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.exists(within: 10))
        try shot(app, "d01_selfie-over-dark")
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15))
        sleep(2)
        try shot(app, "d02_recording-bar-over-dark")
    }

    /// Speaking to a text that waits mid-take: "Text paused · tap ▶ to go on" on the recording card.
    func testThePausedHintOverAWhiteScene() throws {
        try requireFolder()
        // Steady listens for the level while a take records.
        let app = openRecorder(extra: ["-uiTestDemoVoice"])
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "the take never started")
        // The text plays as the take starts: the compact bar's ⏸ stops it (the whole sheet's own button is hidden behind the bar).
        let pauses = app.buttons.matching(NSPredicate(format: "identifier == 'prompter.playButton' AND label == 'Pause'"))
        XCTAssertTrue(pauses.firstMatch.exists(within: 5), "no Pause while the take records")
        let pause = pauses.allElementsBoundByIndex.first { $0.isHittable } ?? pauses.firstMatch
        pause.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let hint = app.element("prompter.textPausedLine")
        if !hint.exists(within: 10) { app.buttons["prompter.showControlsArea"].tap() }
        if !hint.exists(within: 10) { try shot(app, "n04_paused-hint-missing", settle: 0) }
        XCTAssertTrue(hint.exists(within: 1), "no hint while the voice goes on and the text waits")
        try shot(app, "n04_paused-hint", settle: 0)
    }

    /// A video in two parts never put together: its review (Kept in Takes, Marked as best), Before you edit, and the Takes tab with its
    /// stage tag in both layouts.
    func testAPartsVideosScreens() throws {
        try requireFolder()
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestPartsVideo", "plain"])
        let takes = app.cueTabs.element(boundBy: 1)
        XCTAssertTrue(takes.exists(within: 15))
        takes.tap()
        XCTAssertTrue(app.takeRow().exists(within: 5))
        try shot(app, "n05_takes")
        let layout = app.segmentedControls["takes.layout"]
        layout.buttons.element(boundBy: 1).tap()
        try shot(app, "n06_takes-other-layout")
        layout.buttons.element(boundBy: 0).tap()
        app.takeRow().tap()
        XCTAssertTrue(app.element("review.keptInTakes").exists(within: 10))
        try shot(app, "n07_review-kept-in-takes")
        let best = app.buttons["review.bestButton"]
        if best.exists(within: 2) {
            best.tap()
            if app.element("toast").exists(within: 5) { try shot(app, "n08_toast-marked-as-best") }
        }
        app.buttons["review.editVideoButton"].tap()
        XCTAssertTrue(app.buttons["beforeYouEdit.cancel"].exists(within: 10))
        try shot(app, "n09_before-you-edit")
    }

    /// The review of an edited take: its badge in the two languages measured lowest on 17/12 (Bearbeitet, Düzenlendi), and English.
    func testTheEditedBadgeInTheReview() throws {
        try requireFolder()
        for language in ["de", "tr", "en"] {
            let app = CueApp.launch(seeded: true, appLanguage: language)
            let takes = app.cueTabs.element(boundBy: 1)
            XCTAssertTrue(takes.exists(within: 15))
            takes.tap()
            let row = app.takeRow()
            XCTAssertTrue(row.exists(within: 5), language)
            try shot(app, "n11_takes-\(language)")
            row.tap()
            XCTAssertTrue(app.buttons["review.backButton"].exists(within: 10), language)
            try shot(app, "n10_review-edited-\(language)", settle: 2)
            app.terminate()
        }
    }

    // MARK: - Helpers

    private func requireFolder() throws {
        guard try ScreenFolder.folder(Self.key) != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
    }

    private func shot(_ app: XCUIApplication, _ name: String, settle: UInt32 = 1) throws {
        try ScreenFolder.save(app, name, in: Self.key, settle: settle, hierarchy: true)
    }

    private func openRecorder(extra: [String] = []) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera", "-uiTestCameraScene", "FFFFFF"] + extra)
        app.openScriptPage(titled: Self.script)
        app.buttons["detail.recordButton"].tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        return app
    }

    /// A take long enough to pass a sentence, stopped inside the script: the camera stays and the card says the part is in
    /// (`TakeContinuationUITests`).
    private func recordAPart(_ app: XCUIApplication) {
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10))
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "the take never started")
        sleep(7)
        if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
        XCTAssertTrue(record.waitForHittable(timeout: 5))
        record.tap()
        XCTAssertTrue(app.staticTexts["prompter.continuation"].exists(within: 20), "the camera didn't stay after a part")
    }
}
