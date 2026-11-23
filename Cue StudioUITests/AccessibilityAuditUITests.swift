//
//  AccessibilityAuditUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Xcode's accessibility audit on the screens of Cue's common tasks (Apple's Accessibility Nutrition Labels: a creator can do them with
/// VoiceOver): Scripts, a script's page and its menu, the Logbook, Find inspiration, the recorder, a take's review, Clean up's pauses,
/// Takes, Profile, Your universe and its year in review, the paywall, Settings and its pages, and the first flight. What VoiceOver needs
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
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.buttons["review.shareButton"].exists(within: 20) || app.element("review.takeLabel").exists(within: 20))
        found += try audit(app, "Review")
        assertNone(found)
    }

    func testTakesProfileAndThePaywall() throws {
        let app = CueApp.launch(seeded: true, sampleVideo: true)
        let takes = app.cueTabBar.buttons["Takes"]
        XCTAssertTrue(takes.exists(within: 15))
        takes.tap()
        XCTAssertTrue(app.takeRow().exists(within: 8))
        var found = try audit(app, "Takes")
        app.cueTabBar.buttons["Profile"].tap()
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
        let settings = app.cueTabBar.buttons["Settings"]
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
            app.cueTabBar.buttons["Settings"].tap()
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
        let tab = app.cueTabBar.buttons["Profile"]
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
        for step in ["universe", "script", "voice"] {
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
        assertNone(found)
    }

    // MARK: - Helpers

    private func audit(_ app: XCUIApplication, _ screen: String, for types: XCUIAccessibilityAuditType = voiceOver) throws -> [String] {
        var found: [String] = []
        // The system keyboard (its word suggestions are unnamed buttons) isn't the app's.
        let keyboard = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .null
        try app.performAccessibilityAudit(for: types) { issue in
            let element = issue.element
            // Lines that only show where things stand (the screen's HUD line, the recorder's section rail, the review's stage bar, the
            // welcome's wordmark) aren't touched: the hit-area rule is for controls. An issue with no element can't be acted on.
            if issue.auditType == .hitRegion, let element, !Self.controls.contains(element.elementType) { return true }
            if element == nil || element?.frame == .zero { return true }
            if let element, keyboard.contains(element.frame) { return true }
            found.append("[\(screen)] \(issue.compactDescription) · id=\(element?.identifier ?? "") · label=\(element?.label ?? "") · type=\(element?.elementType.rawValue ?? 0) · \(element?.frame ?? .zero)")
            return true
        }
        return found
    }

    private func openSettings(_ app: XCUIApplication) {
        let settings = app.cueTabBar.buttons["Settings"]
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

    private func assertNone(_ found: [String]) {
        for line in found { print("A11Y \(line)") }
        XCTAssertTrue(found.isEmpty, found.joined(separator: "\n"))
    }
}
