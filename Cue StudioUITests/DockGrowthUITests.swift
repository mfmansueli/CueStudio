//
//  DockGrowthUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The dock's idea field (Scripts): two lines at first, growing to five as the idea needs them, and at most 200 characters
/// (`IdeaPromptDraft.maxCharacters`), with a count from 160 on.
@MainActor
final class DockGrowthUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheFieldGrowsToFiveLinesAndStopsAtTwoHundredCharacters() throws {
        let app = CueApp.launch(seeded: true)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 15))
        let twoLines = field.frame.height
        XCTAssertFalse(app.element("ideaCard.counter").exists, "The count only shows near the limit")

        field.tap()
        // Three lines or so: the field is taller than the two it starts with.
        field.typeText(String(repeating: "word ", count: 14))
        let grown = field.frame.height
        XCTAssertGreaterThan(grown, twoLines, "The field did not grow with the idea")
        try shot(app, "1-three-lines")

        // Past five lines (170 characters, and the count shows from 160): it stops growing and scrolls inside.
        field.typeText(String(repeating: "more ", count: 20))
        let atFiveLines = field.frame.height
        XCTAssertGreaterThan(atFiveLines, grown)
        XCTAssertLessThanOrEqual(atFiveLines, twoLines * 2.6, "The field is taller than five lines")
        XCTAssertTrue(app.element("ideaCard.counter").exists(within: 3), "No count near the limit")
        try shot(app, "2-five-lines")

        // More than the limit: what does not fit is not written.
        field.typeText(String(repeating: "extra ", count: 30))
        let value = try XCTUnwrap(field.value as? String)
        XCTAssertEqual(value.count, 200)
        XCTAssertEqual(field.frame.height, atFiveLines, accuracy: 1, "The field kept growing past five lines")
        XCTAssertEqual(app.element("ideaCard.counter").label, "200 of 200 characters")
        try shot(app, "3-at-the-limit")

        // At rest again (the keyboard goes away) it is the two lines it started with, and opens again to what the idea needs.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        XCTAssertTrue(waitUntil(5) { abs(field.frame.height - twoLines) <= 1 }, "The field did not go back to two lines")
        try shot(app, "4-at-rest")
        field.tap()
        XCTAssertTrue(waitUntil(5) { abs(field.frame.height - atFiveLines) <= 1 }, "The field did not open again to five lines")
    }

    func testAShortIdeaKeepsTheFieldTheSizeItHad() throws {
        let app = CueApp.launch(seeded: true)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 15))
        let twoLines = field.frame.height
        field.tap()
        field.typeText("Three things I stopped buying")
        XCTAssertEqual(field.frame.height, twoLines, accuracy: 1)
        XCTAssertFalse(app.element("ideaCard.counter").exists)
    }

    // MARK: - Helpers

    /// A picture of the dock, when `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>` asks for them.
    private func shot(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, "dock-\(name)", in: "CUE_FIDELITY_DIR")
    }
}
