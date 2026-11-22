//
//  PersonalizeUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Settings › Personalize (owner's redesign, 21/10/2026): the live hero says what is chosen; a sky chosen from its card shows in the hero's
/// words; a locked icon stays unchosen; the switches of Feel and the topics are there. `CUE_SCREENSHOT_DIR` keeps pictures.
@MainActor
final class PersonalizeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The sky cards picked across the grid, the diagonals too, with the real movement: each tap leaves exactly that card chosen (the ring
    /// itself is drawn once over the grid, `SelectionRing`, so it glides above the other cards).
    func testEachSkyCardTappedIsTheOnlyOneChosen() {
        let app = CueApp.launch(seeded: true, animations: true)
        openPersonalize(app)
        let skies = ["off", "serene", "adrift", "interstellar"]
        for sky in ["interstellar", "off", "serene", "adrift", "off", "interstellar"] {
            let card = app.buttons["settings.starrySky.\(sky)"]
            XCTAssertTrue(card.exists(within: 5))
            card.tap()
            XCTAssertTrue(card.isSelected, "\(sky) wasn't chosen")
            for other in skies where other != sky {
                XCTAssertFalse(app.buttons["settings.starrySky.\(other)"].isSelected, "\(other) still chosen after \(sky)")
            }
        }
    }

    func testChoosingASkyShowsInTheHeroAndALockedIconStaysUnchosen() throws {
        let app = CueApp.launch(seeded: true)
        openPersonalize(app)
        let hero = app.element("personalize.hero")
        // UI tests start with the sky off (`-uiTestSky off`).
        XCTAssertTrue(hero.label.contains("Default") && hero.label.contains("Off"), hero.label)
        try capture(app, "personalize_1_top")

        // Deep Space opens at 25 videos: tapping it keeps Default.
        app.buttons["settings.appIcon.deepSpace"].tap()
        XCTAssertTrue(app.buttons["settings.appIcon.standard"].isSelected)
        XCTAssertFalse(app.buttons["settings.appIcon.deepSpace"].isSelected)

        let adrift = app.buttons["settings.starrySky.adrift"]
        XCTAssertTrue(adrift.exists(within: 5))
        adrift.tap()
        XCTAssertTrue(adrift.isSelected)
        XCTAssertFalse(app.buttons["settings.starrySky.serene"].isSelected)
        XCTAssertTrue(hero.matches(NSPredicate(format: "label CONTAINS 'Adrift'"), within: 4))
        try capture(app, "personalize_2_adrift")

        app.swipeUp()
        XCTAssertTrue(app.element("settings.celebrations").exists(within: 5))
        XCTAssertTrue(app.element("settings.haptics").exists)
        XCTAssertTrue(app.element("settings.autoTag").exists)
        try capture(app, "personalize_3_bottom")
    }

    // MARK: - Helpers

    private func capture(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, name, settle: 2)
    }

    private func openPersonalize(_ app: XCUIApplication) {
        app.cueTabBar.buttons["Settings"].tap()
        let row = app.element("settings.personalize")
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.element("personalize.hero").exists(within: 5))
    }
}
