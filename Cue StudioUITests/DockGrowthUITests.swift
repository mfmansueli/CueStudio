//
//  DockGrowthUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The dock's idea field (Scripts): two lines at first, growing to five as the idea needs them, then scrolling inside, with room for a whole
/// story (`IdeaPromptDraft.maxCharacters`, 2,000) and a count near the end of it.
@MainActor
final class DockGrowthUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheFieldGrowsToFiveLinesAndALongerIdeaScrollsInsideIt() throws {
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

        // Past five lines (170 characters): it stops growing and scrolls inside.
        field.typeText(String(repeating: "more ", count: 20))
        let atFiveLines = field.frame.height
        XCTAssertGreaterThan(atFiveLines, grown)
        XCTAssertLessThanOrEqual(atFiveLines, twoLines * 2.6, "The field is taller than five lines")
        try shot(app, "2-five-lines")

        // The rest of the idea goes in too (200 characters used to be all), the field the same size and no count yet.
        field.typeText(String(repeating: "extra ", count: 30) + "the end")
        let value = try XCTUnwrap(field.value as? String)
        XCTAssertEqual(value.count, 170 + 180 + 7)
        XCTAssertTrue(value.hasSuffix("the end"))
        XCTAssertEqual(field.frame.height, atFiveLines, accuracy: 1, "The field kept growing past five lines")
        XCTAssertFalse(app.element("ideaCard.counter").exists, "The count only shows near the limit")
        try shot(app, "3-longer-than-the-field")

        // At rest again (the keyboard goes away) it is the two lines it started with, and opens again to what the idea needs.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        XCTAssertTrue(waitUntil(5) { abs(field.frame.height - twoLines) <= 1 }, "The field did not go back to two lines")
        try shot(app, "4-at-rest")
        field.tap()
        XCTAssertTrue(waitUntil(5) { abs(field.frame.height - atFiveLines) <= 1 }, "The field did not open again to five lines")
    }

    /// A story longer than the field takes, dictated: what fits is kept, the count says it is full, and the field is still five lines.
    func testAFullFieldSaysSo() throws {
        let story = String(repeating: String(repeating: "a", count: 59) + " ", count: 35)
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDictation", "speech", "-uiTestDictationText", story])
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 15))
        let twoLines = field.frame.height
        app.buttons["ideaCard.dictate"].tap()
        let counter = app.element("ideaCard.counter")
        XCTAssertTrue(waitUntil(20) { counter.exists && counter.label == "2,000 of 2,000 characters" }, "The full field doesn't say so")
        // The dictation stops at the limit: the words are in the transcript until then, in the field after it. The transcript's height counts its
        // 6 pt of margin above and below, the field's doesn't.
        let transcript = app.element("ideaCard.transcript")
        let height = transcript.exists ? transcript.frame.height - 12 : field.frame.height
        XCTAssertLessThanOrEqual(height, twoLines * 2.6, "The field is taller than five lines")
        try shot(app, "5-at-the-limit")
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
