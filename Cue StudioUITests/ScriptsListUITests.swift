//
//  ScriptsListUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Scripts (v29 · 3.1 and 3.2): the groups READY TO RECORD · DRAFTS · RECORDED, the LET'S CUE! card with its chips, the search
/// and the filter with no results, the first visit's ideas, and the card without Apple Intelligence. The first visit's ways in are
/// `FindInspirationUITests`'.
/// `TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>` saves a picture of each state.
@MainActor
final class ScriptsListUITests: XCTestCase {
    func testTheListIsGroupedByState() throws {
        let app = CueApp.launch(seeded: true)
        XCTAssertTrue(app.element("scripts.group.ready").exists(within: 15))
        XCTAssertTrue(app.element("scripts.group.draft").exists)
        XCTAssertTrue(app.element("scripts.group.recorded").exists)
        // A ready script has its REC pill, a draft "Continue ›", a recorded one "×n ›".
        XCTAssertTrue(app.buttons["row.recordButton"].firstMatch.exists)
        XCTAssertTrue(app.element("row.continue").exists)
        XCTAssertTrue(app.element("row.takes").exists)
        // The card's chips: Format, the platform and the voice.
        XCTAssertTrue(app.buttons["ideaCard.formatChip"].exists)
        XCTAssertTrue(app.buttons["ideaCard.platformChip"].exists)
        XCTAssertTrue(app.buttons["ideaCard.voiceChip"].exists)
        XCTAssertTrue(app.element("ideaCard.anotherIdea").exists)
        try capture(app, "3.2_scripts")
        // A recorded script's line carries its takes and the stage of its video.
        let takes = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '3 takes'")).firstMatch
        for _ in 0..<4 where !takes.exists { app.swipeUp() }
        XCTAssertTrue(takes.exists, "No recorded script's line with its takes")
    }

    func testASearchWithNoResultShowsTheEmptyStateAndTheWayOut() throws {
        let app = CueApp.launch(seeded: true)
        let field = app.openScriptsSearch()
        field.typeText("zzzzzz")
        XCTAssertTrue(app.element("scripts.empty").exists(within: 5))
        XCTAssertFalse(app.element("scripts.group.ready").exists)
        try capture(app, "3.2f_no_results")
        app.buttons["scripts.empty.action"].tap()
        XCTAssertTrue(app.element("scripts.group.ready").exists(within: 5))
    }

    /// The search is the bar's magnifier, beside the Logbook and "+": it opens a field at the top of the list with the keyboard, typing narrows
    /// the list while the dock stays, the field's ✕ gives the whole list back, and the field goes once the keyboard does.
    func testTheMagnifierOpensTheSearchAndTheDockStays() {
        let app = CueApp.launch(seeded: true)
        let dock = app.element("scripts.promptCard")
        XCTAssertTrue(dock.exists(within: 15))
        XCTAssertFalse(app.scriptsSearchField.exists, "the search waits for the magnifier")
        XCTAssertTrue(app.navigationBars.buttons["scripts.logbookButton"].exists)
        XCTAssertTrue(app.navigationBars.buttons["scripts.newButton"].exists)
        let draft = app.staticTexts["Cold showers: one month in"]
        XCTAssertTrue(draft.exists)

        let field = app.openScriptsSearch()
        field.typeText("Oat")
        XCTAssertTrue(app.staticTexts["Oat & Co. · sponsored read"].exists(within: 5))
        XCTAssertFalse(draft.exists)
        XCTAssertTrue(dock.exists, "the dock stays while searching")

        app.element("scripts.search").buttons["Clear search"].tap()
        XCTAssertTrue(draft.exists(within: 5), "the whole list is back")
        XCTAssertTrue(dock.exists)

        // Without words, the field goes with the keyboard. The keyboard's Search key sends it away: a swipe at the top of the list closed the
        // field on an iPhone but not on the iOS 27.0 simulator, so the test closes the keyboard the way that works on both, and says which went.
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.isGone(within: 5), "the keyboard stayed")
        XCTAssertTrue(field.isGone(within: 5), "the empty search stayed after the keyboard went")
    }

    /// The magnifier brings back a search scrolled out of sight with its words, with the keyboard, from anywhere in the list.
    func testTheMagnifierBringsBackASearchScrolledAway() {
        // Larger text, so a few results are enough to scroll the field away.
        let app = CueApp.launch(seeded: true, contentSize: "UICTContentSizeCategoryXXXL")
        let field = app.openScriptsSearch()
        field.typeText("e")
        XCTAssertTrue(app.staticTexts["Cold showers: one month in"].exists(within: 5))
        for _ in 0..<3 where field.exists && field.isHittable { app.swipeUp() }
        XCTAssertFalse(field.exists && field.isHittable, "the field is still in sight: the test proves nothing")

        app.navigationBars.buttons["scripts.searchButton"].tap()
        XCTAssertTrue(field.exists(within: 5), "the magnifier didn't bring the field back")
        XCTAssertTrue(field.isHittable, "the field is out of sight")
        XCTAssertTrue(app.keyboards.firstMatch.exists(within: 5), "the field came back without the keyboard")
        XCTAssertEqual(field.value as? String, "e", "the words stay")
    }

    func testWithoutAppleIntelligenceTheCardSaysWriteItAndOpensADraft() throws {
        let app = CueApp.launch(seeded: false, ai: .none)
        let submit = app.buttons["ideaCard.submit"]
        XCTAssertTrue(submit.exists(within: 15))
        XCTAssertEqual(submit.label, "Write it")
        XCTAssertFalse(app.buttons["ideaCard.voiceChip"].exists, "nothing on the card is violet without Apple Intelligence")
        try capture(app, "3.1_no_ai")
        let field = app.descendants(matching: .any)["ideaCard.field"].firstMatch
        field.tap()
        field.typeText("My morning routine")
        submit.tap()
        XCTAssertTrue(app.buttons["detail.recordButton"].exists(within: 10) || app.textFields["page.titleField"].exists(within: 10))
    }

    func testFindInspirationFromTheFirstVisitWritesAnIdea() throws {
        let app = CueApp.launch(seeded: false)
        let inspiration = app.buttons["ideaCard.inspirationButton"]
        XCTAssertTrue(inspiration.exists(within: 15))
        inspiration.tap()
        let write = app.buttons["inspiration.writeNow"]
        XCTAssertTrue(write.exists(within: 5))
        XCTAssertTrue(app.element("inspiration.card.title").exists(within: 10))
        write.tap()
        XCTAssertTrue(app.buttons["detail.recordButton"].exists(within: 15))
    }

    // MARK: - Helpers

    private func capture(_ app: XCUIApplication, _ name: String) throws {
        // The hierarchy beside the picture, for `tools/contrast/audit.py`.
        try ScreenFolder.save(app, name, hierarchy: true)
    }
}
