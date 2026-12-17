//
//  TakesUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The Takes tab (the pipeline, one card or row per video, platform filter, day sections) and the
/// take review.
@MainActor
final class TakesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testLibraryShowsVideosByDayWithThePipelineAndFilters() {
        let app = openTakes()
        XCTAssertTrue(app.staticTexts["Today"].exists(within: 5))
        XCTAssertTrue(app.staticTexts["Yesterday"].exists)
        XCTAssertTrue(videoRow(app, containing: "3 morning habits").exists)
        XCTAssertTrue(videoRow(app, containing: "3 takes · Best: Take 3").exists)

        // The pipeline: four stages, each with a count, in order.
        XCTAssertTrue(app.element("takes.pipeline").exists)
        for stage in ["pick", "edit", "ready", "shared"] {
            XCTAssertTrue(app.buttons["takes.stage.\(stage)"].exists, "Missing the \(stage) stage")
        }

        // The platform chips filter.
        app.pickFilter("takes.platform.youtube")
        XCTAssertTrue(videoRow(app, containing: "Weekly Q&A").exists(within: 5))
        XCTAssertFalse(videoRow(app, containing: "3 morning habits").exists)
        app.pickFilter("takes.platform.all")

        // A stage in the pipeline shows only its videos; tapping it again shows everything.
        app.buttons["takes.stage.ready"].tap()
        XCTAssertTrue(videoRow(app, containing: "3 morning habits").exists(within: 5))
        XCTAssertFalse(videoRow(app, containing: "Unboxing the Lumen").exists)
        app.buttons["takes.stage.ready"].tap()
        XCTAssertTrue(videoRow(app, containing: "Unboxing the Lumen").exists(within: 5))
    }

    /// The tag on a card is the step it waits for, a button of its own: "PICK A TAKE ›" opens Pick best on that video, and "✦ SHARED" is
    /// no button.
    func testTheStageTagGoesStraightToItsStep() {
        let app = openTakes()
        let shared = stageTag(app, "Shared")
        XCTAssertTrue(app.takeRow(titled: "Unboxing the Lumen").exists(within: 5))
        XCTAssertFalse(shared.exists, "a shared video's tag leads nowhere")
        let pick = stageTag(app, "Pick a take")
        app.scroll(to: pick)
        XCTAssertTrue(pick.exists(within: 5), "the video filmed again after its star waits for a pick")
        pick.tap()
        XCTAssertTrue(app.element("pick.sheet").exists(within: 5), "Pick a take › opens Pick best")
    }

    /// In the list the tag sits in the row's chips (a button there, an action for VoiceOver on the row); the rest of the row opens the review.
    func testAListRowOpensItsReviewBesideItsTag() {
        let app = openTakes()
        layoutSegment(app, "List").tap()
        let row = videoRow(app, containing: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        XCTAssertTrue(app.element("review.takeLabel").exists(within: 5), "the row opens the review")
    }

    func testTheNextLineOpensTheVideoThatWaitsTheLongest() {
        let app = openTakes()
        let next = app.buttons["takes.next"]
        XCTAssertTrue(next.exists(within: 5))
        next.tap()
        XCTAssertTrue(app.element("review.takeLabel").exists(within: 5))
    }

    /// Holding a video (grid and list) lifts its card and shows its actions; the preview is drawn
    /// outside the screen's hierarchy, so it needs every service the card reads.
    func testHoldingAVideoShowsItsActions() {
        let app = openTakes()
        for layout in ["Grid", "List"] {
            layoutSegment(app, layout).tap()
            let row = videoRow(app, containing: "3 morning habits")
            XCTAssertTrue(row.exists(within: 5))
            row.press(forDuration: 1.2)
            XCTAssertTrue(app.buttons["Mark as best"].exists(within: 5) || app.buttons["Best take"].exists,
                          "The \(layout)'s menu never opened")
            XCTAssertTrue(app.buttons["Retake"].exists)
            XCTAssertEqual(app.state, .runningForeground, "Holding a video in the \(layout) closed the app")
            // Out of the menu: a tap on the dimmed screen at its left edge, beside the lifted card and the menu.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
            XCTAssertTrue(app.buttons["Retake"].isGone(within: 5))
        }
    }

    func testReviewOpensPausedAndSwitchesBetweenTakesAndPicksTheBest() {
        let app = openTakes()
        let row = videoRow(app, containing: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()

        let label = app.element("review.takeLabel")
        XCTAssertTrue(label.exists(within: 5))
        XCTAssertTrue(label.label.localizedCaseInsensitiveContains("Take 3"))
        // It opens paused: the play button is there.
        XCTAssertTrue(app.buttons["Play"].exists(within: 5))
        // Above the controls, never on the playhead (it sat on it on a shorter iPhone, centred on the whole screen).
        XCTAssertLessThan(app.buttons["Play"].frame.maxY, app.element("review.scrubber").frame.minY)
        // Where the video is on its way out, and what the length does against the platform (behind the short line, a tap away).
        XCTAssertTrue(app.element("review.stageBar").exists)
        XCTAssertFalse(app.element("review.lengthFit").exists, "The details wait behind the short line")
        app.element("review.summary").tap()
        XCTAssertTrue(app.element("review.lengthFit").exists(within: 3))

        // The pill is a menu: it steps to the other takes of the video.
        for _ in 0..<2 {
            app.element("review.takeLabel").tap()
            XCTAssertTrue(app.buttons["Previous take"].exists(within: 3))
            app.buttons["Previous take"].tap()
        }
        XCTAssertTrue(app.element("review.takeLabel").label.localizedCaseInsensitiveContains("Take 1"))

        app.buttons["review.bestButton"].tap()
        XCTAssertTrue(app.staticTexts["Take 1 marked as best"].exists(within: 5))
        XCTAssertEqual(app.buttons["review.bestButton"].value as? String, "On")
    }

    func testDeletingATakeMovesToAnother() {
        let app = openTakes()
        let row = videoRow(app, containing: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        let delete = app.buttons["review.deleteButton"]
        XCTAssertTrue(delete.exists(within: 5))
        delete.tap()
        // No question first: it is gone at once, and the toast brings Undo for 4 s (04 · F4).
        XCTAssertTrue(app.staticTexts["Take 3 deleted"].exists(within: 5))
        XCTAssertTrue(app.buttons["toast.action"].exists)
        XCTAssertTrue(app.element("review.takeLabel").label.localizedCaseInsensitiveContains("Take 2"))
    }

    func testReviewHasTheV26Actions() {
        let app = openTakes()
        let row = videoRow(app, containing: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        XCTAssertTrue(app.buttons["review.shareButton"].exists(within: 5))
        for id in ["review.editButton", "review.retakeButton", "review.saveButton", "review.scriptButton"] {
            XCTAssertTrue(app.element(id).exists, "Missing \(id)")
        }
        // Share is the one yellow action: it names the platform.
        XCTAssertTrue(app.buttons["review.shareButton"].label.hasPrefix("Share"))
        // Back, the take's menu, the star and the bin are the system's navigation bar.
        let bar = app.navigationBars.firstMatch
        for id in ["review.backButton", "review.bestButton", "review.deleteButton"] {
            XCTAssertTrue(bar.buttons[id].exists, "\(id) isn't in the navigation bar")
        }
        XCTAssertTrue(bar.descendants(matching: .any)["review.takeLabel"].exists)
    }

    // MARK: - Helpers

    private func openTakes() -> XCUIApplication {
        let app = CueApp.launch(seeded: true)
        let tab = app.cueTabs["Takes"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        return app
    }

    /// List | Grid: a segment of the system's segmented control in the navigation bar.
    private func layoutSegment(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.segmentedControls["takes.layout"].buttons[label]
    }

    private func stageTag(_ app: XCUIApplication, _ step: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.stageTag.' AND label == %@", step)).firstMatch
    }

    private func videoRow(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.takeRow(titled: text)
    }

}
