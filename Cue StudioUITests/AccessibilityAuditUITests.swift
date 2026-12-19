//
//  AccessibilityAuditUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Xcode's accessibility audit on the screens of Cue's common tasks (Apple's Accessibility Nutrition Labels: a creator can do them with
/// VoiceOver): Scripts, a script's page and its menu, the Logbook, Find inspiration, creating a script (its ways in, Ultra AI's permission,
/// the star while the AI writes, the page as the words arrive and its tools), the recorder, its countdown and the warning before a short
/// take stops, a take's review, Pick your best take, the export (running, stopped, "Your video is ready"), sharing to the universe, the
/// editor and its panels (each timeline bar an
/// element of its own), Clean up's pauses, Takes, Profile, Your universe and its year in review, the paywall, Settings and its pages, and the
/// first flight with the first voyage's tip. What VoiceOver needs
/// is audited: every control named, found as one element, with the right trait and a reachable size. Contrast and text sizes have
/// their own measures (`PaletteContrastTests`, `tools/contrast/audit.py`, §44); Clean up's cards are also audited for contrast here.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private static let voiceOver: XCUIAccessibilityAuditType = [
        .sufficientElementDescription, .elementDetection, .trait, .hitRegion,
    ]

    private static let controls: Set<XCUIElement.ElementType> = [.button, .switch, .slider, .textField, .textView, .cell, .link, .segmentedControl]

    override func setUp() {
        continueAfterFailure = true
    }

    func testScriptsAndAScriptsPage() throws {
        let app = CueApp.launch(seeded: true)
        XCTAssertTrue(app.buttons["scripts.selectButton"].exists(within: 15))
        var found = try audit(app, "Scripts")
        app.openScriptPage(titled: "Unboxing the Lumen desk lamp")
        found += try audit(app, "Script page")
        app.buttons["page.menuButton"].tap()
        XCTAssertTrue(app.buttons["page.reportProblem"].exists(within: 5))
        found += try audit(app, "Script page menu")
        assertNone(found)
    }

    func testTheRecorderAndATakesReview() throws {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10))
        var found = try audit(app, "Recorder")
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 12))
        found += try audit(app, "Recording")
        assertOneElementEach(app, ["Back to the top", "Play", "Pause"], "Recording")
        app.buttons["prompter.recordButton"].tap()
        // The script is a TikTok one with Creator Rewards' one-minute minimum: a stop seconds in asks first (Stop anyway · Keep recording).
        // Unanswered, the take ran on to the script's end (0:45) and its review came after the waits below had given up (iPhone 17
        // Simulator, 24/11/2026); a faster run made it in time.
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if stopAnyway.exists(within: 3) {
            found += try audit(app, "Stop warning")
            stopAnyway.tap()
        }
        app.openReviewOfTheNewTake()
        XCTAssertTrue(app.buttons["review.shareButton"].exists(within: 20) || app.element("review.takeLabel").exists(within: 20))
        found += try audit(app, "Review")
        assertNone(found)
    }

    func testTakesProfileAndThePaywall() throws {
        let app = CueApp.launch(seeded: true, sampleVideo: true)
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 15))
        takes.tap()
        XCTAssertTrue(app.takeRow().exists(within: 8))
        var found = try audit(app, "Takes")
        app.cueTabs["Profile"].tap()
        let upgrade = app.buttons["profile.upgradeButton"]
        XCTAssertTrue(upgrade.exists(within: 8))
        found += try audit(app, "Profile")
        app.scroll(to: upgrade)
        upgrade.tap()
        XCTAssertTrue(app.descendants(matching: .any)["paywall.benefits"].firstMatch.exists(within: 8))
        // The opening takes 2.4 s: the list's lines arrive one by one, and only then have words to read.
        sleep(3)
        found += try audit(app, "Paywall")
        assertNone(found)
    }

    func testSettings() throws {
        let app = CueApp.launch(seeded: true)
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        XCTAssertTrue(app.descendants(matching: .any)["settings.recording"].firstMatch.exists(within: 8))
        var found = try audit(app, "Settings")
        app.descendants(matching: .any)["settings.recording"].firstMatch.tap()
        found += try audit(app, "Settings › Recording")
        app.pageBackButton.tap()
        app.descendants(matching: .any)["settings.prompter"].firstMatch.tap()
        found += try audit(app, "Settings › Prompter")
        assertNone(found)
    }

    /// The pages under Settings' rows, in the list's order, with the ones a level further in (Input, Font, Safe zone, Permissions), and the
    /// search with something typed (its ✕).
    func testSettingsPages() throws {
        let app = CueApp.launch(seeded: true)
        openSettings(app)
        var found: [String] = []
        // Each page from the list, which the Settings tab brings back (a back button's query can match the page under it).
        for (path, name) in [
            (["settings.recording", "settings.microphone"], "Recording › Microphone"), (["settings.prompter", "settings.font"], "Prompter › Font"),
            (["settings.prompter", "settings.socialSafeZone"], "Prompter › Safe zone"), (["settings.remote"], "Remote"),
            (["settings.personalize"], "Personalize"), (["settings.languageRegion"], "Language & Region"), (["settings.notifications"], "Notifications"),
            (["settings.privacy", "settings.permissions"], "Privacy & AI data › Permissions"), (["settings.acknowledgements"], "Acknowledgements"),
        ] {
            for id in path { openRow(app, id) }
            sleep(1)
            found += try audit(app, "Settings › \(name)")
            app.cueTabs["Settings"].tap()
            XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5), "Settings › \(name) didn't go back to the list")
        }
        app.terminate()
        app.launch()
        openSettings(app)
        let field = app.textFields["settings.searchField"]
        field.tap()
        field.typeText("mirror")
        XCTAssertTrue(app.buttons["Clear"].exists(within: 3))
        found += try audit(app, "Settings › search")
        assertNone(found)
    }

    /// Profile › Your universe: the live year, a planet's card, a sealed year and its story, first and last slide.
    func testYourUniverseAndItsYearInReview() throws {
        let app = CueApp.launch(seeded: false, extraArguments: ["-uiTestUniverse", "sample"])
        let tab = app.cueTabs["Profile"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let link = app.element("profile.universeLink")
        XCTAssertTrue(link.exists(within: 5))
        link.tap()
        XCTAssertTrue(app.element("universe.screen").exists(within: 5))
        sleep(2)
        var found = try audit(app, "Universe")
        app.element("universe.planet.tiktok").tap()
        XCTAssertTrue(app.buttons["universe.planetSeeInTakes"].exists(within: 5))
        found += try audit(app, "Universe › planet")
        app.terminate()
        app.launch()
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        XCTAssertTrue(link.exists(within: 5))
        link.tap()
        XCTAssertTrue(app.buttons["universe.year.previous"].exists(within: 5))
        app.buttons["universe.year.previous"].tap()
        XCTAssertTrue(app.element("universe.sealedBadge").exists(within: 3))
        found += try audit(app, "Universe › sealed year")
        app.buttons["universe.year.next"].tap()
        app.element("universe.reviewRow").tap()
        XCTAssertTrue(app.element("yearInReview.screen").exists(within: 5))
        sleep(1)
        found += try audit(app, "Year in review")
        for _ in 0..<4 { app.element("yearInReview.next").tap() }
        XCTAssertTrue(app.element("yearInReview.share").exists(within: 3))
        sleep(1)
        found += try audit(app, "Year in review › last slide")
        assertNone(found)
    }

    /// Scripts' Logbook, empty and with ideas, and Find inspiration with its card and its open topics.
    func testTheLogbookAndFindInspiration() throws {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestTopics", "finance,food,custom:Daily Routine"])
        let logbook = app.buttons["scripts.logbookButton"]
        XCTAssertTrue(logbook.exists(within: 15))
        logbook.tap()
        let field = app.element("logbook.field")
        XCTAssertTrue(field.exists(within: 5))
        var found = try audit(app, "Logbook")
        field.tap()
        for idea in ["Slow mornings", "Tiny desk setups"] { field.typeText(idea + "\n") }
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "logbook.entry").matches(NSPredicate(format: "count == 2"), within: 5))
        app.navigationBars.buttons["logbook.doneButton"].tap()
        XCTAssertTrue(logbook.exists(within: 5))
        logbook.tap()
        XCTAssertTrue(field.exists(within: 5))
        found += try audit(app, "Logbook › ideas")
        app.navigationBars.buttons["logbook.doneButton"].tap()
        app.openIdeas()
        XCTAssertTrue(app.element("inspiration.card.title").exists(within: 10))
        sleep(1)
        found += try audit(app, "Find inspiration")
        app.buttons["inspiration.filter.all"].tap()
        XCTAssertTrue(app.buttons["inspiration.filter.food"].exists(within: 3))
        found += try audit(app, "Find inspiration › topics")
        assertNone(found)
    }

    /// Clean up's pause cards in the editor: named, one element each with Remove or Keep as their value, Listen at 44 pt, and their
    /// words legible on the card (the marked one's yellow too).
    func testCleanUpsPauseCards() throws {
        let app = EditorApp.open(demo: true, arguments: ["-uiTestDemoTranscript"])
        EditorApp.tapTool(app, "pauses")
        XCTAssertTrue(app.element("edit.pause.0").exists(within: 5))
        sleep(1)
        let found = try audit(app, "Clean up › Pauses", for: Self.voiceOver.union(.contrast))
        assertNone(found)
    }

    func testTheFirstFlight() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTestInMemory", "-uiTestFastAnimations", "-uiTestOnboarding", "-uiTestPermissions", "granted", "-uiTestStubAI",
            "-AppleLanguages", "(en)",
        ]
        app.launch()
        _ = app.buttons.firstMatch.exists(within: 15)
        sleep(4)
        var found = try audit(app, "Welcome")
        for step in ["universe", "voyage", "script", "voice"] {
            app.terminate()
            app.launchArguments = [
                "-uiTestInMemory", "-uiTestFastAnimations", "-uiTestOnboarding", "-uiTestOnboardingStep", step, "-uiTestPermissions", "granted",
                "-uiTestStubAI", "-AppleLanguages", "(en)",
            ]
            app.launch()
            _ = app.buttons.firstMatch.exists(within: 15)
            sleep(3)
            found += try audit(app, "First flight › \(step)")
        }
        app.terminate()
        // The first voyage's tip above the dock, and its list of steps.
        let voyage = CueApp.launch(seeded: false, extraArguments: ["-uiTestVoyage"])
        XCTAssertTrue(voyage.element("voyage.tip.1").exists(within: 10))
        found += try audit(voyage, "First voyage › tip")
        voyage.buttons["voyage.tip.steps"].tap()
        XCTAssertTrue(voyage.element("voyage.steps").exists(within: 5))
        found += try audit(voyage, "First voyage › steps")
        assertNone(found)
    }

    /// Sharing to the universe: the networks, Export options, the explainer of several networks, a network's step and "Did it go live?".
    func testShareToUniverse() throws {
        // Ending the share sheet hands back to the networks' sheet only with real animations (`ShareToUITests.openShare`).
        let app = CueApp.launch(seeded: true, sampleVideo: true, animations: true, extraArguments: ["-uiTestFakeShareSheet"])
        CueApp.openTake(app)
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10))
        share.tap()
        let start = app.buttons["shareFlow.start"]
        XCTAssertTrue(start.exists(within: 120))
        sleep(1)
        var found = try audit(app, "Share › networks")
        app.buttons["shareFlow.options"].tap()
        XCTAssertTrue(app.buttons["exportOptions.back"].exists(within: 5))
        found += try audit(app, "Share › export options")
        app.buttons["exportOptions.back"].tap()
        app.element("shareFlow.network.reels").tap()
        app.element("shareFlow.network.linkedin").tap()
        app.scroll(to: start)
        start.tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.explainerStart"]))
        found += try audit(app, "Share › explainer")
        app.buttons["shareFlow.explainerStart"].tap()
        XCTAssertTrue(app.element("shareFlow.step").exists(within: 5))
        found += try audit(app, "Share › network step")
        for id in ["shareFlow.copyAgain", "shareFlow.editFirst", "shareFlow.postLater"] { assertReach(app.buttons[id], id) }
        app.buttons["shareFlow.send"].tap()
        XCTAssertTrue(app.buttons["debug.share.complete"].exists(within: 20))
        app.buttons["debug.share.complete"].tap()
        XCTAssertTrue(app.element("shareFlow.confirm").exists(within: 20))
        found += try audit(app, "Share › did it go live")
        assertNone(found)
    }

    /// The review while it exports, a take whose export stopped with Cue, and "Your video is ready" with no free export left, then its Pro.
    func testExportStates() throws {
        var app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: ["-uiTestSlowExport"])
        CueApp.openTake(app)
        XCTAssertTrue(app.buttons["review.shareButton"].exists(within: 10))
        app.buttons["review.shareButton"].tap()
        XCTAssertTrue(app.element("review.export.progress").exists(within: 5))
        var found = try audit(app, "Review › exporting")
        app.terminate()
        app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: ["-uiTestStoppedExport"])
        CueApp.openTake(app)
        XCTAssertTrue(app.element("review.exportStopped").exists(within: 5))
        found += try audit(app, "Review › export stopped")
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestExportsLeft", "0"])
        CueApp.openTake(app)
        XCTAssertTrue(app.buttons["review.saveButton"].exists(within: 5))
        app.buttons["review.saveButton"].tap()
        XCTAssertTrue(app.buttons["exportReady.pro"].exists(within: 5))
        found += try audit(app, "Your video is ready")
        assertReach(app.buttons["exportReady.notNow"], "Not now")
        app.buttons["exportReady.pro"].tap()
        XCTAssertTrue(app.buttons["paywall.closeButton"].exists(within: 8))
        // The paywall's lines arrive one by one, and only then have words to read.
        sleep(3)
        found += try audit(app, "Paywall › your video is ready")
        assertNone(found)
    }

    /// The recorder's 3-2-1, then a take's neighbours and Pick your best take.
    func testCountdownAndPickBest() throws {
        var app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        let shutter = app.buttons["prompter.recordButton"]
        XCTAssertTrue(shutter.exists(within: 10))
        shutter.tap()
        XCTAssertTrue(app.element("prompter.countdown").exists(within: 3))
        var found = try audit(app, "Recorder › countdown")
        app.terminate()
        app = CueApp.launch(seeded: true)
        CueApp.openTake(app)
        let pill = app.element("review.takeLabel")
        XCTAssertTrue(pill.exists(within: 5))
        pill.tap()
        let suggest = app.buttons["Suggest best"]
        XCTAssertTrue(suggest.exists(within: 3))
        suggest.tap()
        XCTAssertTrue(app.element("pick.sheet").exists(within: 5))
        XCTAssertTrue(app.element("pick.bestBadge").exists(within: 5))
        sleep(1)
        found += try audit(app, "Pick your best take")
        assertNone(found)
    }

    /// The editor and its panels on the demo edit. Every bar of the timeline is an element of its own (VoiceOver reaches it, a double-tap
    /// picks it): the music's, picked, gives the music's tools.
    func testEditorPanels() throws {
        let app = EditorApp.open(demo: true)
        sleep(1)
        var found = try audit(app, "Editor")
        EditorApp.showEveryTrack(app)
        let music = app.element("edit.timeline.bar.music")
        XCTAssertTrue(music.exists(within: 5), "The music bar isn't an element of its own")
        XCTAssertTrue(music.label.hasPrefix("Music"), music.label)
        XCTAssertTrue(app.element("edit.timeline.bar.voiceOver").exists, "The voice-over bar isn't an element of its own")
        found += try audit(app, "Editor › every track")
        // Where its element is, a finger picks the music (the element's frame is the bar's, as it is scrolled).
        music.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["edit.toolbar.beats"].exists(within: 5), "The music bar didn't pick the music")
        XCTAssertTrue(music.isSelected, "The picked music bar isn't selected")
        found += try audit(app, "Editor › music picked")
        EditorApp.tapTool(app, "volume")
        XCTAssertTrue(app.buttons["edit.panel.apply"].exists(within: 5))
        found += try audit(app, "Editor › music volume")
        apply(app)
        back(app)
        EditorApp.tapTool(app, "captions")
        XCTAssertTrue(app.element("edit.captionLine.0").exists(within: 5))
        found += try audit(app, "Captions")
        app.buttons["edit.captionsStyleButton"].tap()
        XCTAssertTrue(app.buttons["edit.panel.apply"].exists(within: 5))
        found += try audit(app, "Caption style")
        apply(app)
        back(app)
        EditorApp.tapTool(app, "text")
        EditorApp.tapTool(app, "styleAll")
        XCTAssertTrue(app.element("edit.panel.textStyle").exists(within: 5))
        found += try audit(app, "Text style")
        for tab in ["font", "color", "motion"] {
            EditorApp.showTextTab(app, tab)
            sleep(1)
            found += try audit(app, "Text style › \(tab)")
        }
        apply(app)
        back(app)
        EditorApp.tapTool(app, "audio")
        EditorApp.tapTool(app, "voiceOver")
        XCTAssertTrue(app.buttons["edit.panel.apply"].exists(within: 5))
        found += try audit(app, "Voice-over")
        apply(app)
        back(app)
        EditorApp.tapTool(app, "edit")
        EditorApp.tapTool(app, "speed")
        XCTAssertTrue(app.buttons["edit.panel.apply"].exists(within: 5))
        // A rate alone isn't words: VoiceOver hears "Speed" and the rate as its value.
        let rate = app.buttons["edit.speed.0.75"]
        XCTAssertEqual(rate.label, "Speed")
        XCTAssertTrue((rate.value as? String)?.hasSuffix("75×") == true, "\(String(describing: rate.value))")
        found += try audit(app, "Speed")
        apply(app)
        back(app)
        app.buttons["edit.doneButton"].tap()
        XCTAssertTrue(app.buttons["edit.done.share"].exists(within: 5))
        found += try audit(app, "Editor › Done")
        app.swipeDown()
        XCTAssertTrue(app.buttons["edit.fullScreenButton"].exists(within: 5))
        app.buttons["edit.fullScreenButton"].tap()
        sleep(1)
        found += try audit(app, "Editor › full screen")
        assertNone(found)
    }

    /// Creating a script: its ways in, Ultra AI's invitation and permission, the star while the AI writes, the page as the words arrive and
    /// its tools.
    func testCreatingAScript() throws {
        var app = CueApp.launch(seeded: true)
        var found: [String] = []
        for (id, sheet) in [("newScript.format", "format.startSheet"), ("newScript.import", "import.sheet"), ("newScript.answer", "answer.sheet")] {
            let plus = app.buttons["scripts.newButton"]
            XCTAssertTrue(plus.exists(within: 15))
            plus.tap()
            XCTAssertTrue(app.element(id).exists(within: 5), id)
            if id == "newScript.format" { found += try audit(app, "New script") }
            app.element(id).tap()
            XCTAssertTrue(app.element(sheet).exists(within: 5), sheet)
            sleep(1)
            found += try audit(app, "New script › \(sheet)")
            app.terminate()
            app.launch()
        }
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraInvite"])
        XCTAssertTrue(app.element("ultra.invite").exists(within: 15))
        found += try audit(app, "Scripts › Ultra AI's invitation")
        app.buttons["ultra.invite.try"].tap()
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5))
        found += try audit(app, "Ultra AI's permission")
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestStarTransition", "-uiTestWriterStalls"])
        XCTAssertTrue(app.buttons["ideaCard.submit"].exists(within: 15))
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(app.buttons["transition.cancel"].exists(within: 10))
        sleep(2)
        found += try audit(app, "The star while the AI writes")
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestSlowWriting"])
        XCTAssertTrue(app.buttons["ideaCard.submit"].exists(within: 15))
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(app.element("page.writingText").exists(within: 10))
        found += try audit(app, "Script page › writing")
        for (tool, name) in [("page.hookButton", "Hooks"), ("page.improveButton", "Improve"), ("page.platformChip", "Platform")] {
            app.terminate()
            app = CueApp.launch(seeded: true)
            app.openScriptPage(titled: "Unboxing the Lumen desk lamp")
            let button = app.buttons[tool]
            XCTAssertTrue(button.exists(within: 5), tool)
            button.tap()
            sleep(2)
            found += try audit(app, "Script page › \(name)")
        }
        assertNone(found)
    }

    // MARK: - Helpers

    private func audit(_ app: XCUIApplication, _ screen: String, for types: XCUIAccessibilityAuditType = voiceOver) throws -> [String] {
        var found: [String] = []
        // The system keyboard (its word suggestions are unnamed buttons) isn't the app's.
        let keyboard = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .null
        // Cue's mark over a video while the screen is recorded or mirrored (`CaptureWatermark`): on an iPhone under a UI test the system
        // already counts the screen as captured, so the free plan's previews carry it there (never in the Simulator: `ScreenCaptureUITests`).
        // It is the brand's name, a logotype, which WCAG 1.4.3 leaves out of the contrast minimum; every other text over the video is audited.
        let marks = app.descendants(matching: .any).matching(identifier: "captureWatermark").allElementsBoundByIndex.map { $0.frame.insetBy(dx: -1, dy: -1) }
        try app.performAccessibilityAudit(for: types) { issue in
            let element = issue.element
            // Lines that only show where things stand (the screen's HUD line, the recorder's section rail, the review's stage bar, the
            // welcome's wordmark) aren't touched: the hit-area rule is for controls. An issue with no element can't be acted on.
            if issue.auditType == .hitRegion, let element, !Self.controls.contains(element.elementType) { return true }
            if element == nil || element?.frame == .zero { return true }
            if let element, keyboard.contains(element.frame) { return true }
            if issue.auditType == .contrast, let element, marks.contains(where: { $0.contains(element.frame) }) { return true }
            found.append("[\(screen)] \(issue.compactDescription) · id=\(element?.identifier ?? "") · label=\(element?.label ?? "") · type=\(element?.elementType.rawValue ?? 0) · \(element?.frame ?? .zero)")
            return true
        }
        return found
    }

    /// A word drawn as a button answers in its 44 pt (in a sheet that floats a little smaller than the screen, 96% of it): the audit of
    /// the Simulator's iOS doesn't say when only the letters take a finger, an iPhone's does.
    private func assertReach(_ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists, "\(name) isn't there", file: file, line: line)
        let frame = element.frame
        XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), 42, "\(name) answers in \(frame.size) only", file: file, line: line)
    }

    /// The open panel's ✓.
    private func apply(_ app: XCUIApplication) {
        app.buttons["edit.panel.apply"].tap()
    }

    /// The toolbar's ‹, when an item's or a menu's tools are up.
    private func back(_ app: XCUIApplication) {
        let back = app.buttons["edit.toolbar.back"]
        if back.exists(within: 2) { back.tap() }
    }

    private func openSettings(_ app: XCUIApplication) {
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        XCTAssertTrue(app.element("settings.recording").exists(within: 8))
    }

    /// Scrolls down to a row (the list loads them as they come) and opens it.
    private func openRow(_ app: XCUIApplication, _ id: String) {
        let row = app.element(id)
        app.scroll(to: row)
        row.tap()
    }

    /// VoiceOver meets each of these controls once: one element, with its label, and nothing else in the tree saying the same.
    private func assertOneElementEach(_ app: XCUIApplication, _ labels: [String], _ screen: String, file: StaticString = #filePath, line: UInt = #line) {
        for label in labels {
            let elements = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
            let described = elements.map { "type=\($0.elementType.rawValue) id=\($0.identifier) \($0.frame)" }
            print("A11Y-ONCE [\(screen)] \(label): \(described)")
            XCTAssertLessThanOrEqual(elements.count, 1, "[\(screen)] VoiceOver meets \(label) \(elements.count) times: \(described)", file: file, line: line)
        }
    }

    private func assertNone(_ found: [String]) {
        for line in found { print("A11Y \(line)") }
        XCTAssertTrue(found.isEmpty, found.joined(separator: "\n"))
    }
}
