//
//  FirstVoyageUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The first voyage (`-uiTestVoyage`; every other UI test runs without it), as tips: on an empty Scripts the first step's tip above the
/// dock (which never moves), its "Get an idea", the list of steps from "★ 1 OF 6", ✕ for the session and Settings › Personalize bringing
/// the guide back; and, on the sample library (four steps done), the floating tip taking the creator to the editor with Polish it's tip,
/// whose "Skip" moves the tip above the dock on to sharing.
@MainActor
final class FirstVoyageUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    private func goToTab(_ app: XCUIApplication, _ name: String) {
        let tab = app.cueTabs[name]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
    }

    /// With `TEST_RUNNER_CUE_SCREENSHOT_DIR`, the picture and its hierarchy (for `tools/contrast/audit.py`).
    private func capture(_ app: XCUIApplication, _ name: String) {
        try? ScreenFolder.save(app, name, hierarchy: true)
    }

    private func waitForGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        return element.matches(NSPredicate(format: "exists == false"), within: timeout)
    }

    // MARK: - An empty library

    func testAnEmptyLibraryShowsTheFirstTipAboveTheDockAndSettingsBringsItBack() {
        let app = CueApp.launch(seeded: false, extraArguments: ["-uiTestVoyage"])
        let tip = app.element("voyage.tip.1")
        XCTAssertTrue(tip.exists(within: 10), "the first step's tip comes above the dock")
        let dock = app.element("empty.promptCard")
        XCTAssertLessThanOrEqual(tip.frame.maxY, dock.frame.minY + 1, "the tip sits above the dock, not over it")
        XCTAssertTrue(app.buttons["empty.writeButton"].exists, "the ways in are still there")
        XCTAssertTrue(tip.label.contains("Your idea, Cue's draft.") || app.staticTexts["Your idea, Cue's draft."].exists)
        capture(app, "voyage_tip")

        // "Get an idea" opens Find inspiration.
        app.buttons["voyage.tip.primary"].tap()
        XCTAssertTrue(app.element("inspiration.sheet").exists(within: 5), "Get an idea did nothing")
        app.buttons["sheet.closeButton"].firstMatch.tap()
        XCTAssertTrue(waitForGone(app.element("inspiration.sheet")))

        // "★ 1 OF 6" opens every step.
        XCTAssertTrue(tip.exists(within: 5))
        app.buttons["voyage.tip.steps"].tap()
        XCTAssertTrue(app.element("voyage.steps").exists(within: 5))
        for number in 1...6 {
            XCTAssertTrue(app.element("voyage.step.\(number)").exists, "step \(number)")
        }
        XCTAssertEqual(app.element("voyage.step.1").value as? String, "Next")
        XCTAssertEqual(app.element("voyage.step.6").value as? String, "Not done yet")
        app.buttons["sheet.closeButton"].firstMatch.tap()
        XCTAssertTrue(waitForGone(app.element("voyage.steps")))

        // ✕ puts it away for the session.
        app.buttons["voyage.tip.close"].tap()
        XCTAssertTrue(waitForGone(tip), "✕ closed the tip")

        // Settings › Personalize: off and on again brings it back.
        goToTab(app, "Settings")
        let personalize = app.element("settings.personalize")
        app.scroll(to: personalize)
        personalize.tap()
        let toggle = app.switches["settings.firstVoyage"]
        app.scrollAboveTabBar(to: toggle)
        XCTAssertEqual(toggle.value as? String, "1")
        for expected in ["0", "1"] {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            XCTAssertTrue(toggle.matches(NSPredicate(format: "value == %@", expected), within: 4))
        }
        goToTab(app, "Scripts")
        XCTAssertTrue(app.element("voyage.tip.1").exists(within: 8), "Settings brought the guide back, its tip too")
    }

    // MARK: - The tip leads to the next step

    func testTheTipOpensTheEditorWithPolishsTipAndSkippingMovesOnToSharing() {
        let app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: ["-uiTestVoyage"])
        let floating = app.element("voyage.tip.5")
        XCTAssertTrue(floating.exists(within: 10), "four steps done: Polish it's tip floats above the dock")
        let primary = app.buttons["voyage.tip.primary"]
        XCTAssertTrue(primary.waitForHittable(timeout: 10), "Polish it's tip takes no touch")
        primary.tap()
        // The tip leaves and comes back 1.2 s later whenever the screen stops being quiet (`VoyageFloatingTip`): a tap in that moment lands
        // on nothing. Tapped again only while the tip is still there and neither the review nor the editor came up.
        if !app.buttons["edit.backButton"].exists(within: 5), !app.buttons["review.backButton"].exists, primary.isHittable { primary.tap() }

        let tip = app.element("voyage.tip.5")
        XCTAssertTrue(app.buttons["edit.backButton"].exists(within: 15), "the tip opened the editor")
        XCTAssertTrue(tip.exists(within: 10), "the editor opens with Polish it's tip")
        EditorApp.waitUntilReady(app)
        XCTAssertTrue(app.buttons["edit.toolbar.captions"].exists || app.buttons["edit.toolbar.edit"].exists, "the tools are under it")
        app.buttons["voyage.tip.secondary"].tap()
        XCTAssertTrue(waitForGone(tip), "Skip closes the tip")

        app.buttons["edit.backButton"].tap()
        let back = app.buttons["review.backButton"]
        XCTAssertTrue(back.exists(within: 10))
        back.tap()
        XCTAssertTrue(app.element("voyage.tip.6").exists(within: 10), "the tip above the dock moved on to sharing")
    }

    // MARK: - ✕ on the last step

    /// ✕ on Share's tip hides the whole guide: a toast says so, and its Undo brings the tip back, floating on Takes and in Share to universe.
    func testClosingTheShareTipSaysTheGuideIsHiddenAndUndoBringsItBack() {
        let app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: ["-uiTestVoyage"])
        // ✕ on Polish it is its Skip: Share is next, and floats on Takes (Scripts stays quiet after a ✕).
        XCTAssertTrue(app.element("voyage.tip.5").exists(within: 15))
        app.buttons["voyage.tip.close"].tap()
        XCTAssertTrue(waitForGone(app.element("voyage.tip.5")))
        XCTAssertFalse(app.staticTexts["Guide hidden"].exists, "only the last step's ✕ hides the guide")
        goToTab(app, "Takes")
        let tip = app.element("voyage.tip.6")
        XCTAssertTrue(tip.exists(within: 10))
        closeAndUndo(app, tip)

        // A freestyle take has no network of its own, so Share to universe shows the tip too.
        app.takeRow(titled: "Freestyle recording").tap()
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.waitForHittable(timeout: 20))
        share.tap()
        let start = app.element("shareFlow.start")
        XCTAssertTrue(start.exists(within: 120), "the video is made first")
        XCTAssertTrue(tip.exists(within: 10), "no tip in Share to universe")
        closeAndUndo(app, tip, notOver: start.frame)
    }

    /// The toast stays 4 s: nothing slow (a photo, a wait) between the ✕ and its Undo.
    private func closeAndUndo(_ app: XCUIApplication, _ tip: XCUIElement, notOver button: CGRect? = nil) {
        XCTAssertTrue(app.buttons["voyage.tip.close"].waitForHittable(timeout: 5))
        app.buttons["voyage.tip.close"].tap()
        let toast = app.element("toast")
        XCTAssertTrue(toast.exists(within: 3), "✕ hid the guide and said nothing")
        XCTAssertTrue(toast.label.contains("Guide hidden"), toast.label)
        if let button { XCTAssertFalse(toast.frame.intersects(button), "the toast is over the button") }
        // The review under Share to universe has its own toast host, hidden by the sheet: the button in reach is the one on screen.
        let undo = app.buttons.matching(identifier: "toast.action").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(undo, "no Undo in reach")
        undo?.tap()
        XCTAssertTrue(tip.exists(within: 10), "Undo didn't bring the tip back")
        XCTAssertTrue(waitForGone(toast))
    }
}
