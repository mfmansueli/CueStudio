//
//  TryPreviewUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Before you edit with two takes of a part (`-uiTestPartsVideo tries`): ▶︎ beside each opens it full screen (`TryPreviewView`), Next goes to
/// the part's other take, Use this picks the one on screen and ✕ changes nothing.
@MainActor
final class TryPreviewUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testWatchingAPartsTakesAndUsingOne() {
        let app = CueApp.launch(seeded: true, sampleVideo: true, extraArguments: ["-uiTestPartsVideo", "tries"])
        CueApp.openTake(app)
        app.buttons["review.editVideoButton"].tap()
        let takes = app.buttons["beforeYouEdit.takes.1"]
        XCTAssertTrue(takes.exists(within: 10), "no takes to choose from in the second part")
        takes.tap()
        let newest = app.buttons["beforeYouEdit.take.3"], older = app.buttons["beforeYouEdit.take.2"]
        XCTAssertTrue(newest.exists(within: 5) && newest.isSelected, "the newest take isn't the one chosen")
        XCTAssertTrue(older.label.contains("Stopped mid-sentence"), older.label)

        // ▶︎ on the newest: it plays at once, the first of two.
        let watch = app.buttons["beforeYouEdit.preview.3"]
        XCTAssertEqual(watch.label, "Watch Take 3")
        watch.tap()
        let details = app.element("tryPreview.details")
        XCTAssertTrue(details.exists(within: 10), "▶︎ opened nothing")
        XCTAssertTrue(details.label.contains("1 of 2"), details.label)
        XCTAssertTrue(app.buttons["tryPreview.play"].isGone(within: 5), "the take didn't play")

        // Next: the other one, the last, with what its line in the list says.
        let next = app.buttons["tryPreview.next"]
        next.tap()
        XCTAssertTrue(next.isGone(within: 5), "the last take has no next one")
        XCTAssertTrue(details.label.contains("2 of 2") && details.label.contains("Stopped mid-sentence"), details.label)

        // Use this: the list, with that take chosen.
        app.buttons["tryPreview.use"].tap()
        XCTAssertTrue(details.isGone(within: 5), "Use this left the preview up")
        XCTAssertTrue(older.waitForHittable(timeout: 5))
        XCTAssertTrue(older.isSelected && !newest.isSelected, "the take used isn't the one chosen")

        // ✕ after watching the other changes nothing.
        watch.tap()
        let close = app.buttons["tryPreview.close"]
        XCTAssertTrue(close.waitForHittable(timeout: 10))
        close.tap()
        XCTAssertTrue(older.waitForHittable(timeout: 5))
        XCTAssertTrue(older.isSelected && !newest.isSelected, "closing the preview changed the choice")
    }
}
