//
//  AccessibilityAuditUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Xcode's accessibility audit on the screens of Cue's common tasks (Apple's Accessibility Nutrition Labels: a creator can do them with
/// VoiceOver): Scripts, a script's page and its menu, the recorder, a take's review, Takes, Profile, the paywall, Settings and the
/// first flight. What VoiceOver needs is audited: every control named, found as one element, with the right trait and a reachable
/// size. Contrast and text sizes have their own measures (`PaletteContrastTests`, `tools/contrast/audit.py`, §44).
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

    private func audit(_ app: XCUIApplication, _ screen: String) throws -> [String] {
        var found: [String] = []
        try app.performAccessibilityAudit(for: Self.voiceOver) { issue in
            let element = issue.element
            // Lines that only show where things stand (the screen's HUD line, the recorder's section rail, the review's stage bar, the
            // welcome's wordmark) aren't touched: the hit-area rule is for controls. An issue with no element can't be acted on.
            if issue.auditType == .hitRegion, let element, !Self.controls.contains(element.elementType) { return true }
            if element == nil || element?.frame == .zero { return true }
            found.append("[\(screen)] \(issue.compactDescription) · id=\(element?.identifier ?? "") · label=\(element?.label ?? "") · type=\(element?.elementType.rawValue ?? 0) · \(element?.frame ?? .zero)")
            return true
        }
        return found
    }

    private func assertNone(_ found: [String]) {
        for line in found { print("A11Y \(line)") }
        XCTAssertTrue(found.isEmpty, found.joined(separator: "\n"))
    }
}
