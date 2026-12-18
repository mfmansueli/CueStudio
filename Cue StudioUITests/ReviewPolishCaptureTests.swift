//
//  ReviewPolishCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// Pictures of what the owner asked about on 17/12/2026, before and after: Ready to travel and its networks (the share icon, Other apps), Export
/// options (where the captions come from) and the editor's Auto edit sheet as it opens, grows, scrolls, runs and closes, at the default text size
/// and a large one. Opt in with `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`; nothing is asserted beyond each screen opening. Real animations, and a
/// burst of frames while a sheet moves, so a jump shows.
@MainActor
final class ReviewPolishCaptureTests: XCTestCase {
    /// Skips before the launch: without the folder nothing is pictured.
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
    }

    // MARK: - Ready to travel

    func testReadyToTravelTheNetworksAndExportOptions() throws {
        let app = CueApp.launch(seeded: true, sampleVideo: true, animations: true, extraArguments: ["-uiTestFakeShareSheet"])
        CueApp.openTake(app)
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10))
        share.tap()
        let start = app.element("shareFlow.start")
        XCTAssertTrue(start.exists(within: 120))
        start.waitUntilStill()
        try shot(app, "rp01_networks")
        app.scrollViews.firstMatch.swipeUp()
        try shot(app, "rp02_networks-end")
        app.buttons["shareFlow.options"].firstMatch.tap()
        let captions = app.switches["share.captionsToggle"]
        XCTAssertTrue(captions.exists(within: 5))
        try shot(app, "rp03_options")
        captions.switches.firstMatch.tap()
        try shot(app, "rp04_options-toggled")
        captions.switches.firstMatch.tap()
        app.buttons["exportOptions.back"].tap()
        XCTAssertTrue(start.exists(within: 5))
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(app.buttons["ready.shareButton"].exists(within: 5))
        try shot(app, "rp05_ready")
    }

    // MARK: - Auto edit

    /// The demo edit: captions already there, four pauses found.
    func testAutoEditSheet() throws {
        try autoEdit("ae", demo: true)
    }

    /// The plain sample take: no captions yet, so the Captions step is on.
    func testAutoEditSheetOnATakeWithoutCaptions() throws {
        try autoEdit("ae-plain", demo: false)
    }

    func testAutoEditSheetAtALargeTextSize() throws {
        try autoEdit("ae-ax", demo: true, size: "UICTContentSizeCategoryAccessibilityL")
    }

    private func autoEdit(_ name: String, demo: Bool, size: String? = nil) throws {
        let app = EditorApp.open(
            demo: demo, animations: true, arguments: size.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? []
        )
        EditorApp.tapTool(app, "autoEdit")
        try burst(app, "\(name)_01_opening", frames: 6)
        let run = app.descendants(matching: .any)["edit.autoEdit.run"]
        XCTAssertTrue(run.exists(within: 5))
        try shot(app, "\(name)_02_open")
        // The grabber up: the sheet's top edge dragged towards the top of the screen.
        let sheetTop = app.staticTexts["Auto edit"].firstMatch
        if sheetTop.exists {
            sheetTop.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        }
        try burst(app, "\(name)_03_growing", frames: 3)
        try shot(app, "\(name)_04_large")
        app.swipeUp()
        try shot(app, "\(name)_05_scrolled")
        app.swipeDown()
        if run.isHittable {
            run.tap()
            try burst(app, "\(name)_06_running", frames: 4)
            _ = app.descendants(matching: .any)["edit.autoEdit.result.speech"].exists(within: 30)
            try shot(app, "\(name)_07_results")
        }
        let close = app.buttons["sheet.closeButton"]
        if close.exists { close.tap() } else { app.swipeDown(velocity: .fast) }
        try burst(app, "\(name)_08_closing", frames: 4)
        try shot(app, "\(name)_09_closed")
    }

    // MARK: - Helpers

    private func shot(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, name, in: "CUE_FIDELITY_DIR", hierarchy: true)
    }

    /// Frames one after the other, as fast as the simulator gives them, while something moves.
    private func burst(_ app: XCUIApplication, _ name: String, frames: Int) throws {
        for index in 0..<frames {
            try ScreenFolder.save(app, "\(name)-\(index)", in: "CUE_FIDELITY_DIR", settle: 0)
        }
    }
}
