//
//  FirstCelebrationUITests.swift
//  Cue StudioUITests
//

import XCTest

/// D4 · the first celebration (owner, 09/11/2026): the first journey has at most one full screen. The creator's first recording (a freestyle take with
/// the stand-in camera) opens its review with no story over it; posting it right away makes the send-off the celebration, with the first star and
/// the Aurora icon in it and nothing after it; leaving without a post lights the first star on the video's card in Takes, with no screen at all.
@MainActor
final class FirstCelebrationUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testPostingRightAwayIsOneSendOffWithTheFirstStarAndAuroraInIt() {
        let app = recordFirstTake(animations: true)
        XCTAssertTrue(app.buttons["review.backButton"].waitForHittable(timeout: 5), "no story over the review")
        postRightAway(app)

        XCTAssertEqual(app.element("sendoff.headline").label, "FIRST VIDEO · FIRST STAR", "the send-off tells the first star")
        let use = app.buttons["sendoff.icon.use"]
        XCTAssertTrue(use.exists(within: 10), "Aurora is offered in the send-off, once the stars land")
        XCTAssertTrue(app.element("sendoff.icon.title").label.contains("Aurora icon unlocked"), app.element("sendoff.icon.title").label)
        use.tap()
        XCTAssertTrue(app.element("sendoff.icon.inUse").exists(within: 5), "the row says it is in use, and the send-off stays")
        XCTAssertTrue(app.element("sendoff.sheet").exists)

        // "See your universe" ends it the way Done does: no screen after it.
        app.element("sendoff.universeLink").tap()
        XCTAssertTrue(app.element("sendoff.sheet").isGone(within: 10))
        // A moment for a screen that would come after it (a milestone, the first star): none does, the camera is in front.
        sleep(1)
        // The review goes back to the camera it came from; Profile is the tab under it.
        let close = app.buttons["prompter.closeButton"]
        if close.exists(within: 5) {
            XCTAssertTrue(close.waitForHittable(timeout: 5), "a screen covers the camera after the send-off")
            close.tap()
        }
        XCTAssertTrue(app.cueTabBar.buttons["Profile"].isSelected, "See your universe goes to Profile")
        XCTAssertTrue(app.cueTabBar.buttons["Takes"].waitForHittable(timeout: 5), "a screen covers Profile after the send-off")
        // The send-off told the star: Takes doesn't light it again.
        app.cueTabBar.buttons["Takes"].tap()
        let card = firstVideoCard(app)
        XCTAssertTrue(card.exists(within: 10))
        XCTAssertFalse(card.label.contains("First star"), card.label)
    }

    func testLeavingWithoutPostingShowsNoScreenAndLightsTheStarInTakes() {
        let app = recordFirstTake()
        // The review stays the review: no story covers it, now or a moment later.
        sleep(2)
        XCTAssertTrue(app.buttons["review.shareButton"].isHittable, "a screen covers the review")

        app.buttons["review.backButton"].tap()
        let close = app.buttons["prompter.closeButton"]
        XCTAssertTrue(close.exists(within: 10), "back to the camera")
        close.tap()
        let takes = app.cueTabBar.buttons["Takes"]
        XCTAssertTrue(takes.waitForHittable(timeout: 5), "a screen covers the library after the camera")
        takes.tap()
        let card = firstVideoCard(app)
        XCTAssertTrue(card.exists(within: 10))
        XCTAssertTrue(card.matches(NSPredicate(format: "label CONTAINS 'First star'"), within: 5), "lit on the video's card: \(card.label)")

        // Another tab and back: the star stays on its card (told once; `TakesFirstStarTests` covers that it never lights again).
        app.cueTabBar.buttons["Scripts"].tap()
        app.cueTabBar.buttons["Takes"].tap()
        XCTAssertTrue(firstVideoCard(app).label.contains("First star"))
    }

    // MARK: - Helpers

    private func firstVideoCard(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.'")).firstMatch
    }
}
