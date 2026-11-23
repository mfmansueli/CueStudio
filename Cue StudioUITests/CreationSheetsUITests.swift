//
//  CreationSheetsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The creation sheets of phase 3 (+, format, brand brief, import, logbook): each opens, shows what the map says, and
/// can be captured (`TEST_RUNNER_CUE_SCREENSHOT_DIR`).
@MainActor
final class CreationSheetsUITests: XCTestCase {
    func testStartAVideoOffersSixWays() throws {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.newButton"].tap()
        for id in ["newScript.letCue", "newScript.write", "newScript.format", "newScript.import", "newScript.answer", "newScript.freestyle"] {
            XCTAssertTrue(app.element(id).exists(within: 5), "No \(id)")
        }
        try capture(app, "3.5_start_a_video")
    }

    /// "Let Cue draft it" is the creator's own idea: the sheet closes onto the dock's field, keyboard up.
    func testLetCueDraftItOpensTheDockField() {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.newButton"].tap()
        app.element("newScript.letCue").tap()
        XCTAssertTrue(app.keyboards.firstMatch.exists(within: 5), "The dock's field didn't take the keyboard")
        XCTAssertFalse(app.element("inspiration.sheet").exists, "Let Cue draft it opened Cue's ideas")
    }

    /// From Start recording, "New script" is that sheet and doesn't offer recording without a script again.
    func testNewScriptFromStartRecordingDoesNotRepeatFreestyle() {
        let app = CueApp.launch(seeded: true)
        app.cueTabs.element(boundBy: 2).tap()
        let newScript = app.element("startRecording.newScript")
        XCTAssertTrue(newScript.exists(within: 5))
        newScript.tap()
        XCTAssertTrue(app.element("newScript.write").exists(within: 5))
        XCTAssertTrue(app.staticTexts["New script"].exists)
        XCTAssertFalse(app.element("newScript.freestyle").exists)
    }

    func testWithoutAppleIntelligenceLetCueWriteItIsNotOffered() {
        let app = CueApp.launch(seeded: true, ai: .none)
        app.buttons["scripts.newButton"].tap()
        XCTAssertTrue(app.element("newScript.write").exists(within: 5))
        XCTAssertFalse(app.element("newScript.letCue").exists)
    }

    func testTheFormatSheetHasTilesAndOpensABlankDraft() throws {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.newButton"].tap()
        app.element("newScript.format").tap()
        XCTAssertTrue(app.element("format.startSheet").exists(within: 5))
        XCTAssertFalse(app.element("format.auto").exists, "Starting from a format has no Auto")
        XCTAssertTrue(app.element("format.talking").exists)
        XCTAssertTrue(app.element("format.mythFact").exists)
        try capture(app, "F_format_start")
        app.element("format.tutorial").tap()
        app.element("format.confirm").tap()
        XCTAssertTrue(app.pageBackButton.exists(within: 10) || app.textFields["page.titleField"].exists(within: 10))
    }

    func testTheBrandBriefNeedsABrandAndAProduct() throws {
        let app = CueApp.launch(seeded: true)
        app.buttons["ideaCard.formatChip"].tap()
        app.element("format.ad").tap()
        app.element("format.confirm").tap()
        XCTAssertTrue(app.element("brandBrief.sheet").exists(within: 5))
        try capture(app, "B_brand_brief")
        // With nothing filled in, the button explains instead of writing.
        app.element("brandBrief.confirm").tap()
        XCTAssertTrue(app.staticTexts["Add brand and product"].exists(within: 3))
        let brand = app.textFields["brandBrief.name"]
        brand.tap(); brand.typeText("Oat & Co.")
        let product = app.textFields["brandBrief.product"]
        product.tap(); product.typeText("Barista oat milk")
        app.element("brandBrief.confirm").tap()
        // The ad is written into a new script page.
        XCTAssertTrue(app.buttons["detail.recordButton"].exists(within: 15))
    }

    func testImportReviewsTheTextBeforeUsingIt() throws {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.newButton"].tap()
        app.element("newScript.import").tap()
        XCTAssertTrue(app.element("import.sheet").exists(within: 5))
        XCTAssertFalse(app.buttons["import.use"].isEnabled, "Nothing to use yet")
        try capture(app, "I_import")
        let editor = app.element("import.editor")
        editor.tap()
        editor.typeText("Okay, real talk. Save this for payday.")
        XCTAssertTrue(app.buttons["import.use"].isEnabled)
        app.buttons["import.use"].tap()
        XCTAssertTrue(app.buttons["detail.recordButton"].exists(within: 10))
    }

    func testTheLogbookWritesAnIdeaAndShowsItsEmptyState() throws {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.logbookButton"].tap()
        XCTAssertTrue(app.element("logbook.empty").exists(within: 5))
        try capture(app, "3.6_logbook_empty")
        // A field that grows with the idea (a text view to the tests); Return saves it.
        let field = app.element("logbook.field")
        field.tap()
        try capture(app, "3.6_logbook_focused")
        field.typeText("A video about slow mornings")
        try capture(app, "3.6_logbook_typing")
        field.typeText("\n")
        XCTAssertTrue(app.buttons["logbook.write"].exists(within: 5))
        try capture(app, "3.6_logbook_saved")
        // Done is in the navigation bar.
        XCTAssertTrue(app.navigationBars.buttons["logbook.doneButton"].exists)
    }

    /// Typing, the button beside the field is the microphone while it is empty and the arrow that saves once there are words (as in
    /// Messages): where to confirm is never in doubt.
    func testTheButtonBesideTheFieldSavesWhatWasTyped() {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.logbookButton"].tap()
        let field = app.element("logbook.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        XCTAssertTrue(app.element("logbook.captureButton").exists(within: 5), "No microphone beside the empty field")
        field.typeText("Tiny desk setups")
        let save = app.buttons["logbook.save"]
        XCTAssertTrue(save.exists(within: 5), "The button beside the field didn't become Save")
        save.tap()
        XCTAssertTrue(app.element("logbook.entry").exists(within: 5), "The typed idea didn't reach the Logbook")
        XCTAssertTrue(app.element("logbook.captureButton").exists(within: 5), "The field didn't empty for the next idea")
    }

    /// An idea swiped to the left is deleted, the system's way.
    func testSwipingAnIdeaInTheLogbookDeletesIt() {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.logbookButton"].tap()
        let field = app.element("logbook.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap(); field.typeText("Swipe me away\n")
        let entry = app.element("logbook.entry")
        XCTAssertTrue(entry.exists(within: 5))
        // The keyboard stays up for the next idea, and the one just saved comes into view above it.
        XCTAssertTrue(entry.matches(NSPredicate(format: "hittable == true"), within: 5), "The saved idea is under the keyboard")
        // A tap on the page puts the keyboard away; then the idea is swiped.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.isGone(within: 5), "A tap on the page didn't put the keyboard away")
        entry.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.exists(within: 5))
        delete.tap()
        XCTAssertTrue(app.element("logbook.empty").exists(within: 5))
    }

    // MARK: - Ultra AI where Apple Intelligence can't run

    /// The launch of a device that can't run Apple Intelligence, Ultra AI allowed and picked on the dock's chip (DESIGN_PROJECT §57).
    private func launchWithUltraWhereAppleCantRun() -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestAIUnavailable", "device", "-uiTestUltra", "-uiTestUltraAllowed"])
        let chip = app.buttons["ideaCard.writerChip"]
        XCTAssertTrue(chip.exists(within: 15), "No writer chip where Ultra AI is offered")
        chip.tap()
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ultra AI")).firstMatch
        XCTAssertTrue(option.exists(within: 5), "The writer menu has no Ultra AI")
        option.tap()
        XCTAssertTrue(chip.matches(NSPredicate(format: "label CONTAINS %@", "Ultra AI"), within: 5), "Ultra AI isn't the writer")
        return app
    }

    /// With Ultra AI the writer, the Logbook's idea is written (✦ Write, Ultra AI's page), not opened as a blank draft.
    func testWithUltraAIChosenWhereAppleIntelligenceCantRunTheLogbookWrites() {
        let app = launchWithUltraWhereAppleCantRun()
        app.buttons["scripts.logbookButton"].tap()
        let field = app.element("logbook.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("A day in my studio\n")
        let write = app.buttons["logbook.write"].firstMatch
        XCTAssertTrue(write.exists(within: 5))
        XCTAssertFalse(write.label.contains("Write it"), "The Logbook offers to write it by hand: \(write.label)")
        write.tap()
        let editor = app.element("page.editor")
        XCTAssertTrue(editor.matches(NSPredicate(format: "value CONTAINS %@", "Ultra polished opening"), within: 30), "Ultra AI didn't write the idea")
    }

    /// With Ultra AI the writer, "+" offers "Let Cue draft it", which leaves the creator on the dock's field.
    func testWithUltraAIChosenWhereAppleIntelligenceCantRunNewScriptOffersLetCueDraftIt() {
        let app = launchWithUltraWhereAppleCantRun()
        app.buttons["scripts.newButton"].tap()
        let letCue = app.element("newScript.letCue")
        XCTAssertTrue(letCue.exists(within: 5), "\"Let Cue draft it\" is hidden while Ultra AI writes")
        letCue.tap()
        XCTAssertTrue(app.element("ideaCard.field").exists(within: 5))
    }

    // MARK: - Helpers

    private func capture(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, name)
    }
}
