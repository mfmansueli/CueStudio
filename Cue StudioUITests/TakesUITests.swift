//
//  TakesUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The Takes tab (To finish by moment and Finished by day, one card or row per video, the network chips, the search) and the take review.
@MainActor
final class TakesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testToFinishGoesByMomentAndFinishedByDayWithTheNetworks() {
        let app = openTakes()
        let shelf = app.segmentedControls["takes.shelf"]
        XCTAssertTrue(shelf.exists(within: 5))
        // To finish: by the moment each video waits at.
        XCTAssertTrue(app.element("takes.section.moment.ready").exists(within: 5))
        XCTAssertTrue(videoRow(app, containing: "3 morning habits").exists)
        XCTAssertFalse(videoRow(app, containing: "Unboxing the Lumen").exists, "a shared video isn't to finish")

        // Finished: by the day each went out, or of its recording when nothing is known of it.
        XCTAssertTrue(shelf.buttons.element(boundBy: 1).label.hasPrefix("Finished"), shelf.buttons.element(boundBy: 1).label)
        shelf.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.element("takes.section.day.yesterday").exists(within: 5))
        XCTAssertTrue(videoRow(app, containing: "Unboxing the Lumen").exists)
        XCTAssertFalse(videoRow(app, containing: "3 morning habits").exists)

        // The network chips filter the half picked.
        app.pickFilter("takes.platform.youtube")
        XCTAssertTrue(videoRow(app, containing: "Weekly Q&A").exists(within: 5))
        XCTAssertFalse(videoRow(app, containing: "Unboxing the Lumen").exists)
        app.pickFilter("takes.platform.all")
        XCTAssertTrue(videoRow(app, containing: "Unboxing the Lumen").exists(within: 5))
    }

    /// The magnifier, as on Scripts, opens the field with the keyboard; the search finds a title in either half and says where it is.
    func testTheSearchFindsTitlesInBothHalves() {
        let app = openTakes()
        XCTAssertTrue(videoRow(app, containing: "3 morning habits").exists(within: 5))
        XCTAssertFalse(app.element("takes.search").exists, "the field waits for the magnifier")
        app.buttons["takes.searchButton"].tap()
        let field = app.descendants(matching: .any)["takes.search"].searchFields.firstMatch
        XCTAssertTrue(field.exists(within: 5), "the magnifier opened no field")
        field.typeText("lumen")
        XCTAssertTrue(app.element("takes.section.search.shared").exists(within: 5))
        XCTAssertTrue(videoRow(app, containing: "Unboxing the Lumen").exists)
        XCTAssertFalse(videoRow(app, containing: "3 morning habits").exists)
        XCTAssertFalse(app.segmentedControls["takes.shelf"].exists, "the results replace the halves")
    }

    /// The tag on a card is the step it waits for, a button of its own: "POST ›" opens the video on its way to Share, and "✦ SHARED" is
    /// no button.
    func testTheStageTagGoesStraightToItsStep() {
        let app = openTakes()
        layoutSegment(app, "Grid").tap()
        app.segmentedControls["takes.shelf"].buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.takeRow(titled: "Unboxing the Lumen").exists(within: 5))
        XCTAssertFalse(stageTag(app, "Shared").exists, "a shared video's tag leads nowhere")
        app.segmentedControls["takes.shelf"].buttons.element(boundBy: 0).tap()
        let post = stageTag(app, "Post")
        XCTAssertTrue(post.exists(within: 5), "a ready video's tag asks to post it")
        post.tap()
        XCTAssertTrue(app.element("review.takeLabel").exists(within: 5), "Post › opens the video on its way to Share")
    }

    /// Finished tells a video only saved from one posted (a busy library, `-uiTestTakesLibrary`): "SAVED ›" goes on to Share, and a posted video says
    /// where it went and is done.
    func testFinishedTellsSavedFromSharedAndSavedOpensShare() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestTakesLibrary", "-takesLayout", "list"])
        let tab = app.cueTabs["Takes"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        // To finish starts with what can be posted, a few of each.
        let ready = app.element("takes.section.moment.ready")
        XCTAssertTrue(ready.exists(within: 5))
        XCTAssertTrue(ready.frame.minY < app.frame.midY, "Ready to post comes first")
        XCTAssertFalse(videoRow(app, containing: "Treino de 10 minutos").exists, "the fourth waits behind Show all")

        app.segmentedControls["takes.shelf"].buttons.element(boundBy: 1).tap()
        let posted = videoRow(app, containing: "O vídeo de novembro")
        XCTAssertTrue(posted.exists(within: 5))
        XCTAssertTrue(posted.label.contains("Shared with TikTok"), posted.label)
        XCTAssertTrue(videoRow(app, containing: "Dia de mercado").label.contains("Saved"))
        keepScreenshot(app, named: "takes-finished")
        let saved = stageTag(app, "Saved")
        XCTAssertTrue(saved.waitForHittable(timeout: 5), "a video only saved still asks to be posted")
        saved.tap()
        XCTAssertTrue(app.element("review.takeLabel").exists(within: 5), "Saved › opens the video on its way to Share")
    }

    /// Takes opens as a list. The tag sits in the row's chips (a button there, an action for VoiceOver on the row); the rest of the row opens
    /// the review.
    func testAListRowOpensItsReviewBesideItsTag() {
        let app = openTakes()
        XCTAssertTrue(layoutSegment(app, "List").isSelected, "the list is how Takes comes")
        let row = videoRow(app, containing: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        XCTAssertTrue(app.element("review.takeLabel").exists(within: 5), "the row opens the review")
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
        XCTAssertTrue(app.staticTexts["Marked as best"].exists(within: 5))
        XCTAssertEqual(app.buttons["review.bestButton"].value as? String, "On")
    }

    /// The star taken off and given again: the toast says where the video is, the list shows it there, the video's menu asks to pick while it is
    /// to pick, and the other takes go only at the tap on their button, with Undo.
    func testTheStarSaysWhereTheVideoIsAndOffersToDeleteTheOtherTakes() {
        let app = CueApp.launch(seeded: true, sampleVideo: true)
        let tab = app.cueTabs["Takes"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let row = videoRow(app, containing: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        let star = app.buttons["review.bestButton"]
        XCTAssertTrue(star.exists(within: 5))
        star.tap()
        XCTAssertTrue(app.staticTexts["Back in Pick a take"].exists(within: 5))
        app.buttons["review.backButton"].tap()
        XCTAssertTrue(app.element("takes.section.moment.pick").exists(within: 5))

        // To pick: its menu opens the pick, and never stars one unseen.
        XCTAssertTrue(row.waitForHittable(timeout: 5))
        row.press(forDuration: 1.2)
        // The video's tag says the same, under the menu.
        let pick = app.buttons.matching(NSPredicate(format: "label == 'Pick a take' AND NOT identifier BEGINSWITH 'takes.'")).firstMatch
        XCTAssertTrue(pick.exists(within: 5), "a video to pick asks for it in its menu")
        XCTAssertFalse(app.buttons["Mark as best"].exists)
        pick.tap()
        let use = app.buttons["pick.use"]
        XCTAssertTrue(use.exists(within: 10))
        use.tap()
        XCTAssertTrue(app.staticTexts["Marked as best · now in Ready to post"].exists(within: 5))
        let others = toastButton(app)
        XCTAssertTrue(others?.label.hasPrefix("Delete ") == true, "the toast offers the other takes: \(others?.label ?? "no button")")
        keepScreenshot(app, named: "star-toast")
        others?.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ takes? deleted'")).firstMatch.exists(within: 5))
        let undo = toastButton(app)
        XCTAssertEqual(undo?.label, "Undo")
        undo?.tap()
        XCTAssertTrue(app.element("toast").isGone(within: 5))

        // The other takes are back, and the list has the video under Ready to post.
        app.element("review.takeLabel").tap()
        XCTAssertTrue(app.buttons["Suggest best"].exists(within: 3), "the video has several takes again")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.buttons["review.backButton"].tap()
        XCTAssertTrue(row.waitForHittable(timeout: 5))
        keepScreenshot(app, named: "takes-after-the-star")
        XCTAssertFalse(app.element("takes.section.moment.pick").exists)
        XCTAssertTrue(app.element("takes.section.moment.ready").exists)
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
        XCTAssertTrue(app.staticTexts["Take deleted"].exists(within: 5))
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

    private func keepScreenshot(_ app: XCUIApplication, named name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The toast's button in front: under a review, the root draws the same toast out of sight.
    private func toastButton(_ app: XCUIApplication) -> XCUIElement? {
        app.buttons.matching(identifier: "toast.action").allElementsBoundByIndex.first { $0.isHittable }
    }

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
