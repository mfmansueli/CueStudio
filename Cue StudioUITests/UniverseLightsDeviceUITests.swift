//
//  UniverseLightsDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The universe in lines of light on a real iPhone (the owner, 22/11/2026), with the real animations: picture sequences, as attachments, of
/// the Profile's small universe (a new account's ghost, the planets being born, the light behind each) and of Your universe (the opening, the
/// orbits' sheens, the routes' pulses). In memory: nothing stays on the iPhone.
///
/// Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_UNIVERSE_LIGHTS=1 scripts/test.sh device-ui UniverseLightsDeviceUITests` (Ajustes › Desenvolvedor ›
/// Enable UI Automation); the pictures come out with `xcrun xcresulttool export attachments`.
@MainActor
final class UniverseLightsDeviceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["CUE_UNIVERSE_LIGHTS"] != nil else {
            throw XCTSkip("Only on a phone whose owner agreed: TEST_RUNNER_CUE_UNIVERSE_LIGHTS=1")
        }
    }

    /// The sample universe's planets are born on the card the first time the Profile shows them, then go round with their light behind.
    func testThePlanetsAreBornOnTheProfileCard() {
        let app = CueApp.launch(seeded: true, animations: true, extraArguments: ["-uiTestUniverse", "sample"])
        let card = openProfileCard(app)
        film(card, "p1 birth", frames: 14, every: 0.1)
        Thread.sleep(forTimeInterval: 1.5)
        film(card, "p2 lights", frames: 6, every: 0.6)
    }

    /// A new account: the ghost of the first planet waits on the nearest orbit and sends out its ring.
    func testANewAccountWaitsWithAGhost() {
        let app = CueApp.launch(seeded: true, animations: true, extraArguments: ["-uiTestUniverse", "newAccount"])
        let card = openProfileCard(app)
        film(card, "n1 ghost", frames: 8, every: 0.35)
    }

    /// Your universe builds itself, then the orbits' sheens go round and a light runs along each route.
    func testYourUniverseOpensAndItsLightsRun() {
        let app = CueApp.launch(seeded: true, animations: true, extraArguments: ["-uiTestUniverse", "sample"])
        openProfileCard(app).tap()
        film(app, "u1 opening", frames: 16, every: 0.1)
        film(app, "u2 lights", frames: 18, every: 0.4)
    }

    private func openProfileCard(_ app: XCUIApplication) -> XCUIElement {
        let tab = app.cueTabBar.buttons["Profile"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let card = app.descendants(matching: .any)["profile.universeLink"].firstMatch
        XCTAssertTrue(card.exists(within: 10))
        return card
    }

    /// `frames` pictures of `element`, `every` seconds apart (plus the time a picture takes on the iPhone).
    private func film(_ element: XCUIElement, _ name: String, frames: Int, every: TimeInterval) {
        for frame in 0..<frames {
            let shot = XCTAttachment(screenshot: element.screenshot())
            shot.name = String(format: "%@ %02d", name, frame)
            shot.lifetime = .keepAlways
            add(shot)
            Thread.sleep(forTimeInterval: every)
        }
    }
}
