//
//  ButtonPromisesUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A button does what its name says, and every road leads somewhere and back: the findings of walking the whole app as a creator does, kept as tests.
/// Each test is a promise a label makes (the Logbook button listens, "Show every video" shows every video, a switch flips and stays flipped, a tool
/// changes the script and Undo takes it back). The words an AI tool writes are measured on a real iPhone (`ScriptToolsDeviceTests`); here the stub writer
/// marks each tool, so what is checked is that the button runs its own tool and tells the truth about it.
@MainActor
final class ButtonPromisesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - The Logbook button

    func testATapOnTheLogbookButtonListensUntilItIsTappedAgain() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDictation", "speech", "-uiTestDictationText", "a video about slow mornings"])
        app.buttons["scripts.logbookButton"].tap()
        let button = app.element("logbook.captureButton")
        XCTAssertTrue(button.exists(within: 5))
        button.tap()
        // A tap is not a hold, and it is not nothing: it keeps listening and says how to finish.
        XCTAssertTrue(app.element("logbook.tapToFinish").exists(within: 5), "A tap on the button did nothing")
        // The words run over the field while it listens (`LogbookLiveCaption`), and the next tap saves them.
        let caption = app.element("logbook.liveCaption")
        let heard = NSPredicate(format: "label CONTAINS 'slow mornings'")
        XCTAssertTrue(caption.matches(heard, within: 10), "Nothing was heard")
        button.tap()
        XCTAssertTrue(app.element("logbook.entry").exists(within: 10), "The idea it heard did not reach the Logbook")
        XCTAssertFalse(app.element("logbook.tapToFinish").exists)
    }

    func testHoldingTheLogbookButtonCapturesWhileItIsHeld() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDictation", "speech", "-uiTestDictationText", "one more idea"])
        app.buttons["scripts.logbookButton"].tap()
        let button = app.element("logbook.captureButton")
        XCTAssertTrue(button.exists(within: 5))
        button.press(forDuration: 2.5)
        XCTAssertTrue(app.element("logbook.entry").exists(within: 10))
        XCTAssertFalse(app.element("logbook.tapToFinish").exists, "A hold ended with the finger and has no tap to finish")
    }

    func testATapWhereNothingCanListenSaysWhyAndStops() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDictation", "unavailable"])
        app.buttons["scripts.logbookButton"].tap()
        let button = app.element("logbook.captureButton")
        XCTAssertTrue(button.exists(within: 5))
        button.tap()
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'turn speech into text' OR label CONTAINS 'recognize'")).firstMatch
                .exists(within: 5),
            "No reason was given"
        )
        XCTAssertFalse(app.element("logbook.tapToFinish").exists, "It keeps listening to nothing")
    }

    // MARK: - The card's "another idea"

    /// "↻" is a promise of another idea: ten taps bring many different ones, not the same three over and over (the starters are three for each topic;
    /// the model's, six at a time, take their place).
    func testAnotherIdeaKeepsBringingNewOnes() {
        let app = CueApp.launch(seeded: true)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 15))
        let another = app.element("ideaCard.anotherIdea")
        XCTAssertTrue(another.exists(within: 10))
        // Let the first batch of the model's ideas arrive (the stub answers at once).
        sleep(2)
        var shown = Set<String>()
        for _ in 0..<10 {
            shown.insert(field.value as? String ?? "")
            another.tap()
            usleep(300_000)
        }
        XCTAssertGreaterThanOrEqual(shown.count, 8, "↻ brought only \(shown.count) different ideas in ten taps: \(shown)")
    }

    // MARK: - The tools of "Improve script"

    func testEachToolOfASponsoredScriptRunsItsOwnToolAndUndoTakesItBack() {
        let app = CueApp.launch(seeded: true)
        app.openScriptPage(titled: "Oat & Co. · sponsored read")
        let original = editorText(app)
        for tool in ["inMyVoice", "strongerCTA", "fitToTime"] {
            openImprove(app)
            let button = app.buttons["improve.tool.\(tool)"]
            XCTAssertTrue(button.exists(within: 5), "No \(tool) in the sheet of a sponsored script")
            scrollSheet(app, to: button)
            button.tap()
            XCTAssertTrue(app.buttons["toast.action"].exists(within: 10), "\(tool): nothing was said")
            XCTAssertTrue(editorText(app).contains("Rewritten with \(tool)."), "\(tool): the script is not what the tool wrote")
            app.buttons["toast.action"].tap()
            XCTAssertEqual(editorText(app), original, "\(tool): Undo did not bring the script back")
        }
    }

    /// A tool's rewrite is a step of the page's undo history, after the toast has gone too: ⌘Z (an iPad's keyboard) takes it back, ⌘⇧Z puts it
    /// back, and with the keyboard up the cues bar's ↶ takes it back once nothing typed is left to undo; typing still undoes as typing.
    func testAToolsRewriteIsUndoneWithCommandZAndTheCuesBarAfterTheToast() {
        let app = CueApp.launch(seeded: true)
        app.openScriptPage(titled: "Oat & Co. · sponsored read")
        let original = editorText(app)
        openImprove(app)
        let tool = app.buttons["improve.tool.strongerCTA"]
        scrollSheet(app, to: tool)
        tool.tap()
        let toastAction = app.buttons["toast.action"]
        XCTAssertTrue(toastAction.exists(within: 10), "The tool said nothing")
        let rewritten = editorText(app)
        XCTAssertNotEqual(rewritten, original, "The tool didn't rewrite the script")
        XCTAssertTrue(toastAction.isGone(within: 10), "The toast never went")
        app.typeKey("z", modifierFlags: .command)
        let editor = app.element("page.editor")
        XCTAssertTrue(editor.matches(NSPredicate(format: "value == %@", original), within: 5), "⌘Z didn't take the rewrite back")
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertTrue(editor.matches(NSPredicate(format: "value == %@", rewritten), within: 5), "⌘⇧Z didn't put the rewrite back")
        // The keyboard up: typing is undone first, then the rewrite.
        editor.tap()
        let undo = app.buttons["cuesBar.undo"]
        XCTAssertTrue(undo.exists(within: 5))
        XCTAssertTrue(undo.isEnabled, "↶ can't take the rewrite back")
        undo.tap()
        XCTAssertTrue(
            editor.matches(NSPredicate(format: "value == %@", original), within: 5), "↶ didn't put the words back as they were: \(editorText(app))"
        )
        editor.typeText(" Zebra")
        XCTAssertTrue(editorText(app).contains("Zebra"))
        undo.tap()
        XCTAssertFalse(editorText(app).contains("Zebra"), "↶ didn't take the typing back")
    }

    func testDisclosureGoesUpFrontOnceAndSaysSoTheSecondTime() {
        let app = CueApp.launch(seeded: true)
        app.openScriptPage(titled: "Oat & Co. · sponsored read")
        openImprove(app)
        scrollSheet(app, to: app.buttons["improve.tool.addDisclosure"])
        app.buttons["improve.tool.addDisclosure"].tap()
        XCTAssertTrue(app.staticTexts["Disclosure added up front"].exists(within: 5))
        XCTAssertTrue(editorText(app).contains("paid partnership"))
        openImprove(app)
        scrollSheet(app, to: app.buttons["improve.tool.addDisclosure"])
        app.buttons["improve.tool.addDisclosure"].tap()
        XCTAssertTrue(app.staticTexts["Disclosure is already first"].exists(within: 5))
    }

    func testEachToolOfAPlainScriptRunsItsOwnToolAndUndoTakesItBack() {
        let app = CueApp.launch(seeded: true)
        app.openScriptPage(titled: "Unboxing the Lumen desk lamp")
        let original = editorText(app)
        for tool in ["fixGrammar", "moreEnergy"] {
            openImprove(app)
            let button = app.buttons["improve.tool.\(tool)"]
            XCTAssertTrue(button.exists(within: 5), "No \(tool) in the sheet")
            // The sheet opens half way: the tool may be further down the list.
            scrollSheet(app, to: button)
            button.tap()
            if !app.buttons["toast.action"].exists(within: 3) {
                let said = app.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.count > 12 && $0.count < 80 }
                XCTFail("\(tool) said: \(said)")
                snap(app, "tool-\(tool)")
            }
            XCTAssertTrue(app.buttons["toast.action"].exists, "\(tool): nothing was said")
            XCTAssertTrue(editorText(app).contains("Rewritten with \(tool)."))
            app.buttons["toast.action"].tap()
            XCTAssertEqual(editorText(app), original)
        }
    }

    func testATranslationIsANewScriptAndTheOriginalStays() {
        let app = CueApp.launch(seeded: true)
        app.openScriptPage(titled: "Unboxing the Lumen desk lamp")
        let original = editorText(app)
        openImprove(app)
        scrollSheet(app, to: app.buttons["improve.tool.translate"])
        app.buttons["improve.tool.translate"].tap()
        let spanish = app.buttons["Spanish"]
        XCTAssertTrue(spanish.exists(within: 5), "The translate menu offers no language")
        spanish.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'version saved'")).firstMatch.exists(within: 10))
        XCTAssertEqual(editorText(app), original, "The script that was translated changed")
        app.pageBackButton.tap()
        // A new script beside the original. Its title is the one the writer gave, one line with no language glued to it (`ScriptTitle`):
        // the test writer leaves the title's words as they were.
        let rows = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'scripts.row.' AND label CONTAINS %@", "Unboxing the Lumen desk lamp")
        )
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 10), "The translation isn't a script of its own")
        XCTAssertFalse(app.scriptRowExists(containing: "(Spanish)"), "The language was glued to the title")
    }

    func testAToolHasNothingToWorkOnInABlankScript() {
        let app = CueApp.launch(seeded: true)
        app.buttons["scripts.newButton"].tap()
        app.buttons["newScript.write"].tap()
        // A blank script opens with the keyboard on its title: the bar has the ✓ that hides it, and the menu comes back once it is down.
        let hideKeyboard = app.buttons["page.hideKeyboard"]
        if hideKeyboard.exists(within: 5) { hideKeyboard.tap() }
        XCTAssertTrue(app.buttons["page.menuButton"].exists(within: 5))
        openImprove(app)
        scrollSheet(app, to: app.buttons["improve.tool.moreEnergy"])
        app.buttons["improve.tool.moreEnergy"].tap()
        XCTAssertTrue(
            app.staticTexts["Write a few lines. Cue builds on them."].exists(within: 5),
            "A tool ran on a script with nothing in it, or said nothing"
        )
        XCTAssertFalse(editorText(app).contains("Rewritten"))
    }

    // MARK: - Takes

    func testAnEmptyFilteredListOffersEveryVideoBack() {
        let app = CueApp.launch(seeded: true)
        goToTab(app, "Takes")
        let ready = app.buttons["takes.stage.ready"]
        XCTAssertTrue(ready.exists(within: 10))
        ready.tap()
        // YouTube's video is shared, none ready (a network with no videos has no chip).
        app.pickFilter("takes.platform.youtube")
        let empty = app.element("takes.emptyStage")
        XCTAssertTrue(empty.exists(within: 5), "A list with nothing in it said nothing")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'YouTube'")).count > 0, "It does not say which platform has nothing")
        let showAll = app.buttons["takes.showAll"]
        if !showAll.exists(within: 5) { snap(app, "takes-empty") }
        XCTAssertTrue(showAll.exists, "An empty list is a dead end")
        showAll.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.'")).firstMatch.exists(within: 5))
        XCTAssertFalse(app.element("takes.emptyStage").exists)
        XCTAssertFalse(ready.isSelected, "The stage is still picked after showing everything")
    }

    // MARK: - Settings

    func testEverySwitchOfSettingsFlipsAndKeepsItsValue() {
        let app = CueApp.launch(seeded: true)
        let pages: [(page: String, switches: [String])] = [
            ("recording", ["settings.grid"]),
            ("prompter", ["settings.cues", "settings.showReadingLine", "settings.mirrorText", "settings.flipVertically"]),
            ("personalize", ["settings.autoTag", "settings.celebrations", "settings.haptics"]),
        ]
        // Each page once to flip every switch, once to see each kept its value and flip it back.
        for (page, ids) in pages {
            openSettingsPage(app, page)
            var before: [String?] = []
            var after: [String?] = []
            for id in ids {
                let toggle = app.switches[id]
                app.scrollAboveTabBar(to: toggle)
                before.append(toggle.value as? String)
                XCTAssertTrue(toggle.isEnabled, "\(id) is off for good")
                flip(toggle)
                after.append(value(of: toggle, differentFrom: before.last ?? nil))
                XCTAssertNotEqual(before.last, after.last, "\(id): the switch did not flip")
            }
            // Out of the page and back: each is still as it was left.
            backToSettings(app)
            openSettingsPage(app, page)
            usleep(500_000)
            for (index, id) in ids.enumerated() {
                let again = app.switches[id]
                app.scrollAboveTabBar(to: again)
                let left = after[index]
                XCTAssertEqual(again.value as? String, left, "\(id): the choice was forgotten")
                flip(again)
                // A tap that lands while the page is still settling after it was opened is lost on a busy simulator: a person taps again.
                if value(of: again, differentFrom: left) == left {
                    usleep(800_000)
                    flip(again)
                }
                XCTAssertEqual(value(of: again, differentFrom: left), before[index], "\(id): it does not flip back")
            }
            backToSettings(app)
        }
    }

    func testFlippingTheTextVerticallyKeepsTheSettingsPageWhereItWas() {
        let app = CueApp.launch(seeded: true)
        openSettingsPage(app, "prompter")
        let toggle = app.switches["settings.flipVertically"]
        app.scrollAboveTabBar(to: toggle)
        let before = toggle.frame.minY
        snap(app, "flip-before")
        flip(toggle)
        sleep(1)
        snap(app, "flip-after")
        XCTAssertTrue(toggle.exists(within: 3), "The switch left the page when it was tapped")
        XCTAssertEqual(toggle.frame.minY, before, accuracy: 4, "The page moved under the finger")
    }

    func testEveryRowOfMyCueVoiceOpensItsEditorFromSettings() {
        let app = CueApp.launch(seeded: true)
        openSettingsPage(app, "myCueVoice")
        XCTAssertTrue(app.element("voicePage").exists(within: 10))
        let rows = ["role", "topics", "audience", "watch", "tone", "style", "formats", "openings", "endings", "phrases", "avoid", "examples"]
        var opened = 0
        for row in rows {
            let button = app.buttons["voicePage.row.\(row)"]
            if !button.exists { app.swipeUp() }
            guard button.exists(within: 3) else { continue }
            app.scroll(to: button)
            button.tap()
            let editor = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'voice.editor.'")).firstMatch
            XCTAssertTrue(editor.exists(within: 5), "The row \(row) opens nothing")
            opened += 1
            let done = app.buttons["voice.editor.done"]
            XCTAssertTrue(done.exists(within: 5), "The editor of \(row) has no way out")
            done.tap()
            XCTAssertTrue(app.element("voicePage").exists(within: 5), "Done in the editor of \(row) did not come back to the page")
        }
        XCTAssertGreaterThanOrEqual(opened, 8, "Too few rows were found to open")
    }

    // MARK: - Helpers

    /// A picture of the screen as it is, for the failures that need looking at (`TEST_RUNNER_CUE_HUNT_DIR=<folder>`).
    private func snap(_ app: XCUIApplication, _ name: String) {
        try? ScreenFolder.save(app, "promise-\(name)", in: "CUE_HUNT_DIR", settle: 0, hierarchy: true)
    }

    /// The value a switch has once it has had a moment to change (a tap is answered a frame later).
    private func value(of toggle: XCUIElement, differentFrom old: String?) -> String? {
        let deadline = Date().addingTimeInterval(4)
        func current() -> String? { toggle.exists ? toggle.value as? String : old }
        while Date() < deadline, current() == old { usleep(200_000) }
        return current()
    }

    /// A finger on the switch itself, where a person puts it (the row's middle is its words).
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private func goToTab(_ app: XCUIApplication, _ name: String) {
        let tab = app.cueTabs[name]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
    }

    /// The page's own "Improve" chip (the only way into Improve: the menu doesn't repeat it).
    private func openImprove(_ app: XCUIApplication) {
        let chip = app.buttons["page.improveButton"]
        XCTAssertTrue(chip.exists(within: 5), "The page has no Improve button")
        chip.tap()
        if !app.buttons["improve.tool.inMyVoice"].exists(within: 5) { snap(app, "improve-sheet") }
        XCTAssertTrue(app.buttons["improve.tool.inMyVoice"].exists, "The Improve sheet did not open")
    }

    /// The sheet opens half way, with the tool further down its list: drag its list up until the tool is fully on the screen.
    private func scrollSheet(_ app: XCUIApplication, to button: XCUIElement) {
        var drags = 0
        while button.frame.maxY > app.frame.height - 40, drags < 5 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
            drags += 1
        }
    }

    private func editorText(_ app: XCUIApplication) -> String {
        (app.element("page.editor").value as? String) ?? ""
    }

    private func openSettingsPage(_ app: XCUIApplication, _ id: String) {
        goToTab(app, "Settings")
        let row = app.element("settings.\(id)")
        app.scroll(to: row)
        row.tap()
    }

    private func backToSettings(_ app: XCUIApplication) {
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5))
    }
}

private extension XCUIApplication {
    /// A script row of Scripts whose title has `text`.
    func scriptRowExists(containing text: String) -> Bool {
        buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scripts.row.' AND label CONTAINS %@", text)).firstMatch.exists(within: 5)
    }
}
