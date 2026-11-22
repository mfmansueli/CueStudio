//
//  ExportProgressUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The review while it exports: "Exporting · N%" and whether Cue can be left (UI tests have no continued tasks: Cue stays
/// open), and a take whose export stopped with Cue last time saying so. With `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>` each
/// state is captured with its hierarchy, for `tools/contrast/audit.py`.
@MainActor
final class ExportProgressUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheReviewShowsTheExportWhileItRuns() throws {
        let app = openReview(["-uiTestSlowExport"])
        app.buttons["review.shareButton"].tap()
        let card = app.descendants(matching: .any)["review.export.progress"]
        XCTAssertTrue(card.exists(within: 5), "No progress while exporting")
        XCTAssertTrue(card.label.contains("Exporting"), card.label)
        XCTAssertTrue(card.label.contains("Keep Cue open until it’s done."), card.label)
        try capture(app, "export-progress")
        // Gone once the file is made.
        XCTAssertTrue(app.descendants(matching: .any)["ready.sheet"].exists(within: 120))
        XCTAssertFalse(card.exists)
    }

    func testATakeWhoseExportStoppedSaysSoUntilClosed() throws {
        let app = openReview(["-uiTestStoppedExport"])
        let card = app.descendants(matching: .any)["review.exportStopped"]
        XCTAssertTrue(card.exists(within: 5), "The stopped export isn't told")
        XCTAssertTrue(app.buttons["review.exportStopped.save"].exists)
        try capture(app, "export-stopped")
        app.buttons["review.exportStopped.close"].tap()
        XCTAssertFalse(card.exists(within: 2))
    }

    // MARK: - Helpers

    private func openReview(_ arguments: [String]) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: arguments)
        CueApp.openTake(app)
        XCTAssertTrue(app.buttons["review.shareButton"].exists(within: 10))
        return app
    }

    private func capture(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, name, in: "CUE_FIDELITY_DIR", settle: 0, hierarchy: true)
    }
}
