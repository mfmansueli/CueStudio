//
//  ColorCuesUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Colour is never the only cue (Apple's Differentiate Without Color criteria). A hook that runs long says so in Script details beyond its
/// orange, for everyone; and `-uiTestDifferentiateWithoutColor` turns the setting on for the whole app, its sheets included, which is what
/// `ColorCuesDeviceUITests` photographs screen by screen.
@MainActor
final class ColorCuesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// "Cold showers: one month in" opens on nine words (3.6 s, past the 3.5 s target): its Hook chip has a ⚠ and VoiceOver hears
    /// "Too long"; the oat milk ad opens on seven ("Stop buying oat milk that does this.") and its chip says nothing more.
    func testAHookThatRunsLongSaysSoBeyondItsColour() {
        let app = CueApp.launch(seeded: true)
        openDetails(app, of: "Cold showers: one month in")
        let hook = app.buttons["detail.blockChip.0"]
        XCTAssertTrue(hook.exists(within: 5), "No Hook chip in Script details")
        XCTAssertEqual(hook.value as? String, "Too long", "A long hook is said by its colour alone")
        app.buttons["sheet.closeButton"].firstMatch.tap()
        XCTAssertTrue(hook.isGone(within: 5), "Script details stayed")
        app.pageBackButton.tap()
        openDetails(app, of: "Oat & Co. · sponsored read")
        XCTAssertTrue(hook.exists(within: 5), "No Hook chip in Script details")
        XCTAssertNotEqual(hook.value as? String, "Too long", "A hook within its time is called too long")
    }

    /// Find inspiration (a sheet) reads the setting from the argument: its chosen topic's chip takes a ✓, which only its width shows a
    /// test (the ✓ is only seen; the chip says it is selected to VoiceOver either way).
    func testTheLaunchArgumentTurnsDifferentiateWithoutColorOnInASheet() {
        let plain = chosenTopicWidth(differentiatesWithoutColor: false)
        let differentiated = chosenTopicWidth(differentiatesWithoutColor: true)
        XCTAssertGreaterThan(differentiated - plain, 10, "No ✓ on the chosen topic: \(plain) pt without the argument, \(differentiated) pt with it")
    }

    // MARK: - Helpers

    private func openDetails(_ app: XCUIApplication, of title: String) {
        app.openScriptPage(titled: title)
        // A draft opens writing: the page's ✓ puts the keyboard away and brings the ••• back to the bar.
        let hideKeyboard = app.buttons["page.hideKeyboard"]
        if hideKeyboard.exists(within: 3) { hideKeyboard.tap() }
        let menu = app.buttons["page.menuButton"]
        XCTAssertTrue(menu.exists(within: 5), "No ••• on \(title)'s page")
        menu.tap()
        let details = app.buttons["Script details"]
        XCTAssertTrue(details.exists(within: 5), "No Script details in the menu")
        details.tapMenuItem(opening: app.buttons["details.type"], reopening: menu)
        XCTAssertTrue(app.buttons["details.type"].exists(within: 5), "Script details didn't open")
    }

    private func chosenTopicWidth(differentiatesWithoutColor: Bool) -> CGFloat {
        let app = CueApp.launch(
            seeded: true, extraArguments: ["-uiTestTopics", "fitness"] + (differentiatesWithoutColor ? ["-uiTestDifferentiateWithoutColor"] : [])
        )
        app.openIdeas()
        let chip = app.buttons["inspiration.filter.all"]
        XCTAssertTrue(chip.exists(within: 5), "No chosen topic in Find inspiration")
        XCTAssertTrue(chip.isSelected)
        let width = chip.frame.width
        app.terminate()
        return width
    }
}
