//
//  ScriptEndUITests.swift
//  Cue StudioUITests
//

import XCTest

/// "Stop when script ends" (owner, 18/12/2026): at the script's end, once the creator is quiet, the recording card counts 5 s down
/// ("Script finished · stopping in 5 · tap to keep recording"); a tap keeps the take recording, speaking holds it, and after the first
/// take it stopped, the review says once where to change it. Steady over the stand-in camera (the Simulator can't recognize speech).
@MainActor
final class ScriptEndUITests: XCTestCase {
    /// A Reels script: no length goal to ask about first (a TikTok one short of 1:00 asks instead, as Stop does).
    private static let script = "Unboxing the Lumen desk lamp"

    override func setUp() {
        continueAfterFailure = false
    }

    func testATapKeepsTheTakeRecordingPastTheEnd() {
        let app = recordToTheEnd()
        let line = app.element("prompter.scriptEndLine")
        XCTAssertTrue(line.exists(within: 90), "no countdown at the script's end")
        // For tools/contrast/audit.py: the line on the recording card, over the camera.
        try? ScreenFolder.save(app, "scriptEnd_line", settle: 0, hierarchy: true)
        line.tap()
        XCTAssertTrue(line.isGone(within: 3), "the countdown went on after the tap")
        sleep(7)
        XCTAssertTrue(app.element("prompter.recordingBadge").exists, "the take stopped though the creator tapped to keep it")
        XCTAssertFalse(line.exists, "the countdown came back for a take kept recording")
    }

    /// Nothing tapped: the take stops, its review says once where to change it, and the tip opens Camera settings at the switch.
    func testTheTakeStopsAndTheReviewSaysWhereToChangeIt() {
        let app = recordToTheEnd()
        XCTAssertTrue(app.element("prompter.scriptEndLine").exists(within: 90), "no countdown at the script's end")
        XCTAssertTrue(app.element("prompter.recordingBadge").isGone(within: 10), "the take didn't stop after the countdown")
        let open = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Change it in Camera settings'")).firstMatch
        XCTAssertTrue(open.waitForHittable(timeout: 15), "no tip on the review after the first stop at the script's end")
        try? ScreenFolder.save(app, "scriptEnd_tip", hierarchy: true)
        open.tap()
        let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Stop when script ends'")).firstMatch
        XCTAssertTrue(toggle.waitForHittable(timeout: 5), "Camera settings didn't open at Stop when script ends")
        XCTAssertEqual(toggle.value as? String, "1", "the switch isn't on")
        app.buttons["camera.doneButton"].tap()
        // A second take stopped the same way: the tip said it once.
        app.buttons["review.retakeButton"].tap()
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10), "no record button after Retake")
        if !app.element("prompter.recordingBadge").exists { record.tap() }
        XCTAssertTrue(app.element("prompter.scriptEndLine").exists(within: 90), "no countdown at the second take's end")
        XCTAssertTrue(app.element("prompter.recordingBadge").isGone(within: 10), "the second take didn't stop")
        XCTAssertTrue(app.buttons["review.retakeButton"].exists(within: 15), "no review after the second take")
        sleep(3)
        XCTAssertFalse(app.element("scriptEnd.tip").exists, "the tip came back after the second stop")
    }

    /// The creator goes on speaking after the script (the stand-in microphone never stops): nothing counts and the take goes on.
    func testSpeakingHoldsTheStop() {
        let app = recordToTheEnd(extra: ["-uiTestDemoVoice"])
        let line = app.element("prompter.scriptEndLine")
        // Past the sample script's ~20 s at the first-use speed, with room to spare.
        for _ in 0..<60 {
            XCTAssertFalse(line.exists, "a countdown while the creator speaks")
            sleep(1)
        }
        XCTAssertTrue(app.element("prompter.recordingBadge").exists, "the take stopped while the creator spoke")
    }

    /// The largest accessibility size: the line takes a row of its own under the card's controls, whole on the screen, and still keeps the take.
    func testTheLineFitsAtTheLargestTextSize() {
        let app = recordToTheEnd(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let line = app.element("prompter.scriptEndLine")
        XCTAssertTrue(line.exists(within: 90), "no countdown at the script's end")
        try? ScreenFolder.save(app, "scriptEnd_line_ax5", settle: 0, hierarchy: true)
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(line.frame), "the line runs off the screen: \(line.frame) in \(screen)")
        line.tap()
        XCTAssertTrue(line.isGone(within: 3), "the tap didn't keep the take")
        XCTAssertTrue(app.element("prompter.recordingBadge").exists)
    }

    // MARK: - Helpers

    private func recordToTheEnd(extra: [String] = [], contentSize: String? = nil) -> XCUIApplication {
        executionTimeAllowance = 240
        let app = CueApp.launch(seeded: true, contentSize: contentSize, extraArguments: ["-uiTestDemoCamera"] + extra)
        app.openScriptPage(titled: Self.script)
        app.buttons["detail.recordButton"].tap()
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10), "no record button")
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "the take never started")
        return app
    }
}
