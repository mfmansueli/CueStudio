//
//  TryPreviewUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Before you edit with two takes of a part (`-uiTestPartsVideo tries`): ▶︎ beside each opens it full screen (`TryPreviewView`), Next and
/// a swipe go round the part's takes, Use this picks the one on screen and ✕ changes nothing.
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

        XCTAssertTrue(app.element("tryPreview.scrubber").exists, "no scrubber over the part's stretch")

        // Next: the other one, with what its line in the list says; then the first again, and back.
        let next = app.buttons["tryPreview.next"]
        next.tap()
        wait(for: details, toSay: "2 of 2")
        XCTAssertTrue(details.label.contains("Stopped mid-sentence"), details.label)
        next.tap()
        wait(for: details, toSay: "1 of 2")
        swipe(app, left: true)
        wait(for: details, toSay: "2 of 2")
        swipe(app, left: false)
        wait(for: details, toSay: "1 of 2")
        next.tap()
        wait(for: details, toSay: "2 of 2")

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

    // MARK: - Helpers

    private func wait(for details: XCUIElement, toSay words: String, line: UInt = #line) {
        let says = expectation(for: NSPredicate(format: "label CONTAINS %@", words), evaluatedWith: details)
        XCTAssertEqual(XCTWaiter.wait(for: [says], timeout: 5), .completed, "\(words) never came: \(details.label)", line: line)
    }

    /// Across the video, in the free space above the panel.
    private func swipe(_ app: XCUIApplication, left: Bool) {
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.35))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        (left ? right : middle).press(forDuration: 0.05, thenDragTo: left ? middle : right)
    }
}
