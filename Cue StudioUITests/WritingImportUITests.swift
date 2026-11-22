//
//  WritingImportUITests.swift
//  Cue StudioUITests
//

import XCTest

/// "Import my writing": a creator brings texts from other apps, Cue reads them on the iPhone and says what it heard, and they keep it (or not).
/// The model is a stand-in (`-uiTestStubAI`); the numbers are the real analysis.
@MainActor
final class WritingImportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Three short texts, each a dozen words or more, separated the way the sheet asks.
    private let writing = [
        "Okay, real talk. Do you really need a gym membership to get stronger this year? I do not think so. Save this for later!",
        "Okay, real talk. Why are your shoulders always sore after every single workout? You skip the warm up. Save this for later!",
        "Okay, real talk. Is your protein actually enough for the training you do every week? Most people guess. Save this for later!",
    ].joined(separator: "\n---\n")

    func testBringingTextsReadingAndKeepingWhatCueHeard() {
        let app = CueApp.launch(seeded: true, ai: .stub, animations: false)
        openImport(app)
        XCTAssertFalse(app.buttons["import.read"].isEnabled, "nothing to read yet")
        bringTexts(app)
        XCTAssertFalse(app.buttons["import.read"].isEnabled, "the creator has not said these are their own words")
        XCTAssertTrue(app.element("import.count").label.contains("3"))
        sayTheyWroteThem(app)
        XCTAssertTrue(app.buttons["import.read"].isEnabled)
        capture(app, "import_1_collect")
        app.buttons["import.read"].tap()

        XCTAssertTrue(app.element("import.review").exists(within: 20))
        XCTAssertTrue(app.element("import.summary").label.contains("3"))
        capture(app, "import_2_review")
        XCTAssertTrue(app.element("import.finding.tones").exists, "the stand-in model said how they sound")
        XCTAssertTrue(app.element("import.finding.phrases").exists, "'Okay, real talk' comes back in every text")
        app.buttons["import.accept"].tap()

        XCTAssertTrue(app.element("voice.import.count").exists(within: 5), "the editor shows what was imported")
        XCTAssertFalse(app.buttons["voice.import"].exists)
    }

    /// The day after: the creator opens "What Cue sends" and finds what they imported in it, and the page row says how many excerpts there are.
    func testWhatCueSendsShowsWhatWasImportedAndTheRowCountsIt() {
        let app = CueApp.launch(seeded: true, ai: .stub, animations: false)
        openImport(app)
        bringTexts(app)
        sayTheyWroteThem(app)
        app.buttons["import.read"].tap()
        XCTAssertTrue(app.element("import.review").exists(within: 20))
        app.buttons["import.accept"].tap()
        XCTAssertTrue(app.element("voice.import.count").exists(within: 5))
        app.buttons["voice.editor.done"].tap()
        let row = app.element("voicePage.row.examples")
        // The editor is still closing: scrolling to a row that isn't laid out yet can't tell whether it is hittable.
        XCTAssertTrue(row.exists(within: 10))
        app.scroll(to: row)
        XCTAssertTrue(row.label.contains("Imported"), "the row says how many were imported: \(row.label)")
        let sends = app.element("voicePage.sends")
        app.scroll(to: sends)
        sends.tap()
        let brief = app.element("voice.sends.brief")
        XCTAssertTrue(brief.exists(within: 5))
        XCTAssertTrue(brief.label.contains("Here is how they write"), "the brief holds the creator's own sentences")
        XCTAssertTrue(brief.label.contains("Okay, real talk"))
        capture(app, "import_what_cue_sends")
    }

    func testForgettingWhatWasImportedBringsTheButtonBack() {
        let app = CueApp.launch(seeded: true, ai: .stub, animations: false)
        openImport(app)
        bringTexts(app)
        sayTheyWroteThem(app)
        app.buttons["import.read"].tap()
        XCTAssertTrue(app.element("import.review").exists(within: 20))
        app.buttons["import.accept"].tap()
        let forget = app.buttons["voice.import.forget"]
        XCTAssertTrue(forget.exists(within: 5))
        forget.tap()
        XCTAssertTrue(app.buttons["voice.import"].exists(within: 5))
    }

    func testAFewWordsAreSaidNotToBeEnoughAndTheCreatorCanGoBack() {
        let app = CueApp.launch(seeded: true, ai: .stub, animations: false)
        openImport(app)
        let field = app.textViews["import.field"].exists ? app.textViews["import.field"] : app.textFields["import.field"]
        field.tap()
        field.typeText("hello there")
        app.buttons["import.add"].tap()
        XCTAssertTrue(app.element("import.pasteEmpty").exists(within: 5))
        XCTAssertFalse(app.buttons["import.read"].isEnabled)
    }

    func testCancellingWhileCueReadsKeepsTheTexts() {
        // The stand-in model never answers here, so Cue is still reading when Cancel is tapped (it used to answer at once, and the review
        // could replace the reading screen between seeing Cancel and tapping it).
        let app = CueApp.launch(seeded: true, ai: .stub, animations: false, extraArguments: ["-uiTestWriterStalls"])
        openImport(app)
        bringTexts(app)
        sayTheyWroteThem(app)
        app.buttons["import.read"].tap()
        let cancel = app.buttons["import.cancel"]
        XCTAssertTrue(cancel.exists(within: 10))
        cancel.tap()
        XCTAssertTrue(app.element("import.count").exists(within: 10))
        XCTAssertTrue(app.element("import.count").label.contains("3"))
    }

    func testWithoutAppleIntelligenceTheImportStillWorksWithTheMeasures() {
        let app = CueApp.launch(seeded: true, ai: .none, animations: false)
        openImport(app)
        bringTexts(app)
        sayTheyWroteThem(app)
        app.buttons["import.read"].tap()
        XCTAssertTrue(app.element("import.review").exists(within: 20))
        XCTAssertTrue(app.element("import.finding.phrases").exists)
        XCTAssertFalse(app.element("import.finding.tones").exists, "no model, no tone")
    }

    /// The sheet is in the creator's language, and in a language that reads from right to left it still holds together.
    func testTheSheetSpeaksTheAppLanguageInPortugueseAndArabic() {
        for (language, title) in [("pt", "Importar meus textos"), ("ar", "استيراد كتاباتي")] {
            let app = CueApp.launch(seeded: true, ai: .stub, appLanguage: language, animations: false)
            openImport(app)
            XCTAssertTrue(app.staticTexts[title].exists(within: 5), "\(language): the title is translated")
            XCTAssertFalse(app.staticTexts["Import my writing"].exists, "\(language): no English left on the sheet")
            capture(app, "import_collect_\(language)")
            bringTexts(app)
            sayTheyWroteThem(app)
            app.buttons["import.read"].tap()
            XCTAssertTrue(app.element("import.review").exists(within: 20))
            capture(app, "import_review_\(language)")
            app.terminate()
        }
    }

    // MARK: - Helpers

    /// Pictures are saved when `TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>` is set.
    private func capture(_ app: XCUIApplication, _ name: String) {
        try? ScreenFolder.save(app, name)
    }

    private func openImport(_ app: XCUIApplication) {
        // Profile is the one before the last tab (Scripts, Takes, Record, Profile, Settings), whatever language its name is in.
        XCTAssertTrue(app.cueTabBar.exists(within: 15))
        let tabs = app.cueTabBar.buttons.allElementsBoundByIndex
        let tab = tabs.count >= 2 ? tabs[tabs.count - 2] : app.cueTabBar.buttons["Profile"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let setUp = app.buttons["profile.setUpVoiceButton"]
        XCTAssertTrue(setUp.exists(within: 5))
        setUp.tap()
        app.buttons["voiceSetup.skipRole"].tap()
        app.buttons["voiceSetup.saveButton"].tap()
        app.buttons["voiceSetup.niche.food"].tap()
        app.buttons["voiceSetup.saveButton"].tap()
        app.buttons["voiceSetup.audience.parents"].tap()
        app.buttons["voiceSetup.saveButton"].tap()
        app.buttons["voiceSetup.tone.casual"].tap()
        app.buttons["voiceSetup.saveButton"].tap()
        XCTAssertTrue(app.element("profile.voiceSentence").exists(within: 5))
        let edit = app.buttons["profile.editVoice"]
        app.scroll(to: edit)
        edit.tap()
        let row = app.element("voicePage.row.examples")
        app.scroll(to: row)
        row.tap()
        let importButton = app.buttons["voice.import"]
        XCTAssertTrue(importButton.exists(within: 5))
        capture(app, "examples_editor_\(app.launchArguments.contains("ar") ? "ar" : "en")")
        importButton.tap()
        XCTAssertTrue(app.element("import.sheet").exists(within: 5))
    }

    /// "I wrote these myself" on. With the keyboard still up from the texts, a tap can land while the sheet settles and change nothing
    /// (22/11/2026: the switch stayed off and Read my writing stayed dimmed): the creator would look and tap again.
    private func sayTheyWroteThem(_ app: XCUIApplication) {
        let own = app.switches["import.own"]
        let on = NSPredicate(format: "value == '1'")
        own.tap()
        if !own.matches(on, within: 2) { own.tap() }
        XCTAssertTrue(own.matches(on, within: 3), "I wrote these myself stayed off")
    }

    private func bringTexts(_ app: XCUIApplication) {
        let field = app.textViews["import.field"].exists ? app.textViews["import.field"] : app.textFields["import.field"]
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText(writing)
        app.buttons["import.add"].tap()
        XCTAssertTrue(app.element("import.count").exists(within: 5))
    }
}
