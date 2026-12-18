//
//  DockWaveUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The Scripts dock's invitations (`-uiTestDockWave`; UI tests have them off otherwise), read from `dock.motionLog` instead of filmed: the
/// wave runs through the first row once per arrival at Scripts, the buttons still answer while it runs, and it stops for good once two
/// different buttons were used (the owner, 17/12/2026); the caret resting at the start of the idea goes as soon as the field is touched and
/// stays away while it holds words. Real animations.
@MainActor
final class DockWaveUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testTheWaveComesOnEachArrivalUntilTwoButtonsWereUsed() {
        let app = launch()
        XCTAssertTrue(waitFor(app, "waving=on", within: 12), "No wave on Scripts: \(log(app))")
        // A tap while the wave runs opens what it always opens.
        app.buttons["ideaCard.formatChip"].tap()
        XCTAssertTrue(app.element("format.confirm").exists(within: 5), "Format didn't open during the wave")
        app.element("format.confirm").tap()
        XCTAssertTrue(app.element("format.confirm").isGone(within: 5))

        // Back on Scripts from the sheet: an arrival, a wave (only one button used so far).
        XCTAssertTrue(waitFor(app, "wave=2", within: 10), "No wave after the sheet: \(log(app))")
        app.buttons["ideaCard.platformChip"].tap()
        let row = app.buttons["destination.reels"]
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        XCTAssertTrue(row.isGone(within: 5))

        // Two buttons used: no wave again, on this arrival or the next.
        sleep(5)
        XCTAssertEqual(value(app, "wave"), "2", "A wave after two buttons were used")
        app.cueTabs["Takes"].tap()
        sleep(1)
        app.cueTabs["Scripts"].tap()
        sleep(5)
        XCTAssertEqual(value(app, "wave"), "2", "A wave after two buttons were used, back from Takes")
    }

    /// The writer's menu and My Cue Voice count as used buttons like the others (the writer is a menu, the voice opens its questions): with
    /// both used, no wave again.
    func testTheWriterAndTheVoiceCountAsUsedButtons() {
        let app = launch(["-uiTestUltra", "-uiTestUltraAllowed"])
        XCTAssertTrue(waitFor(app, "waving=on", within: 12), "No wave on Scripts: \(log(app))")
        XCTAssertTrue(waitFor(app, "waving=off", within: 5))
        app.buttons["ideaCard.writerChip"].tap()
        let apple = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Apple Intelligence")).firstMatch
        XCTAssertTrue(apple.exists(within: 5), "The writer's menu didn't open")
        apple.tap()
        XCTAssertTrue(apple.isGone(within: 5))
        app.buttons["ideaCard.voiceChip"].tap()
        let sheet = app.element("voiceSetup.sheet")
        XCTAssertTrue(sheet.exists(within: 5), "My Cue Voice didn't open")
        let waves = value(app, "wave")
        let notNow = app.buttons.matching(NSPredicate(format: "label IN {'Not now', 'Close'}")).firstMatch
        XCTAssertTrue(notNow.exists(within: 3))
        notNow.tap()
        XCTAssertTrue(sheet.isGone(within: 5))

        // Back on Scripts from the sheet is an arrival, but two buttons were used: no wave, now or after Takes.
        sleep(5)
        XCTAssertEqual(value(app, "wave"), waves, "A wave after the writer and the voice were used: \(log(app))")
        app.cueTabs["Takes"].tap()
        sleep(1)
        app.cueTabs["Scripts"].tap()
        sleep(5)
        XCTAssertEqual(value(app, "wave"), waves, "A wave after the writer and the voice were used, back from Takes")
    }

    /// The search field's keyboard is typing too: the arrival's wave waits while it is up, and comes once it is down.
    func testTheWaveWaitsWhileTheSearchHasTheKeyboard() {
        let app = launch()
        // Straight away, before Scripts has been still long enough for the arrival's wave (2.5 s).
        let magnifier = app.buttons["scripts.searchButton"]
        XCTAssertTrue(magnifier.exists(within: 5))
        magnifier.tap()
        XCTAssertTrue(app.keyboards.firstMatch.exists(within: 5), "The search didn't take the keyboard")
        sleep(6)
        XCTAssertEqual(value(app, "wave"), "0", "A wave under the search's keyboard: \(log(app))")
        // The keyboard down: the arrival still has its wave.
        app.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.isGone(within: 5), "Return kept the keyboard")
        XCTAssertTrue(waitFor(app, "wave=1", within: 10), "No wave once the keyboard went: \(log(app))")
    }

    func testTheRestingCaretGoesWhileTypingAndTheWaveWaits() {
        let app = launch()
        XCTAssertEqual(value(app, "caret"), "on", "No caret at the start of the idea")
        let field = app.descendants(matching: .any)["ideaCard.field"].firstMatch
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        XCTAssertTrue(waitFor(app, "caret=off", within: 3), "The caret stayed with the keyboard up")
        let waves = value(app, "wave")
        field.typeText("Morning light")
        sleep(4)
        XCTAssertEqual(value(app, "caret"), "off", "A caret beside the words typed")
        XCTAssertEqual(value(app, "wave"), waves, "A wave while typing")
        // The keyboard away, the words stay: no caret before them.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        XCTAssertTrue(waitFor(app, "caret=off", within: 3))
        sleep(1)
        XCTAssertEqual(value(app, "caret"), "off", "A caret came back over typed words")
    }

    // MARK: - Helpers

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, animations: true, extraArguments: ["-uiTestDockWave", "-uiTestDockMotionLog"] + extra)
        XCTAssertTrue(app.descendants(matching: .any)["dock.motionLog"].exists(within: 15))
        return app
    }

    private func log(_ app: XCUIApplication) -> String {
        app.descendants(matching: .any)["dock.motionLog"].label
    }

    /// What `dock.motionLog` says for `key` ("wave", "waving", "caret").
    private func value(_ app: XCUIApplication, _ key: String) -> String? {
        log(app).split(separator: " ").map { $0.split(separator: "=").map(String.init) }.first { $0.count == 2 && $0[0] == key }?[1]
    }

    /// `dock.motionLog` says `pair` ("wave=2") within `timeout`, read every tenth of a second.
    private func waitFor(_ app: XCUIApplication, _ pair: String, within timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if log(app).split(separator: " ").contains(Substring(pair)) { return true }
            usleep(100_000)
        }
        return false
    }
}
