//
//  EditorMotionUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The editor's motion tools on the sample take: Format › Follow face (it needs a format that crops), Stabilize on a clip,
/// Speed › Curve, and Reverse.
@MainActor
final class EditorMotionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFollowFaceTurnsOnInACroppingFormatAndHasAPace() {
        let app = EditorApp.open()
        EditorApp.tapTool(app, "format")
        let follow = app.descendants(matching: .any)["edit.crop.followFace"]
        XCTAssertTrue(follow.exists(within: 5))
        app.buttons["edit.crop.1:1"].tap()
        follow.tap()
        XCTAssertEqual(follow.value as? String, "On")
        let pace = app.buttons["edit.crop.followPace.calm"]
        XCTAssertTrue(pace.exists(within: 5))
        pace.tap()
        XCTAssertTrue(pace.isSelected)
        EditorApp.capture(app, "motion-follow-face")
        app.buttons["edit.undoButton"].tap()
        XCTAssertTrue(app.buttons["edit.crop.followPace.natural"].isSelected)
    }

    /// F16: low tiles keep Follow face in view as the panel opens; it stays off when a format that crops is picked; Reset (the header)
    /// goes back to the recording's 9:16, and Undo brings the picked format back.
    func testAspectRatioKeepsFollowFaceInViewAndResets() {
        let app = EditorApp.open()
        EditorApp.tapTool(app, "format")
        let follow = app.descendants(matching: .any)["edit.crop.followFace"]
        XCTAssertTrue(follow.exists(within: 5))
        XCTAssertTrue(follow.isHittable, "Follow face shows without scrolling the panel")
        let reset = app.buttons["edit.panel.reset"]
        XCTAssertFalse(reset.exists)
        app.buttons["edit.crop.1:1"].tap()
        XCTAssertTrue(app.buttons["edit.crop.1:1"].isSelected)
        XCTAssertEqual(follow.value as? String, "Off", "Picking a format never turns Follow face on")
        XCTAssertTrue(reset.exists(within: 5))
        EditorApp.capture(app, "aspect-ratio-reset")
        reset.tap()
        XCTAssertTrue(app.buttons["edit.crop.9:16"].isSelected)
        XCTAssertTrue(reset.isGone(within: 5))
        app.buttons["edit.undoButton"].tap()
        XCTAssertTrue(app.buttons["edit.crop.1:1"].isSelected)
    }

    func testStabilizeSpeedCurveAndReverseOnAClip() {
        let app = EditorApp.open()
        openClipTool(app, "stabilize")
        let standard = app.buttons["edit.stabilize.standard"]
        XCTAssertTrue(standard.exists(within: 5))
        standard.tap()
        XCTAssertTrue(standard.isSelected)
        EditorApp.capture(app, "motion-stabilize")
        app.buttons["edit.panel.apply"].tap()

        openClipTool(app, "speed")
        let curve = app.buttons["edit.speed.mode.curve"]
        XCTAssertTrue(curve.exists(within: 5))
        curve.tap()
        let hero = app.buttons["edit.speed.curve.hero"]
        XCTAssertTrue(hero.exists(within: 5))
        hero.tap()
        XCTAssertTrue(hero.isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["edit.speed.curvePoint.1"].exists)
        EditorApp.capture(app, "motion-speed-curve")
        app.buttons["edit.panel.apply"].tap()

        openClipTool(app, "reverse")
        XCTAssertTrue(EditorApp.toastSays(app, "Reversed", timeout: 30))
    }

    // MARK: - Helpers

    /// A tool of the clip under the playhead: Edit picks it when its tools aren't showing (the main bar has Split too).
    private func openClipTool(_ app: XCUIApplication, _ id: String) {
        if !app.buttons["edit.toolbar.back"].exists {
            let edit = app.buttons["edit.toolbar.edit"]
            XCTAssertTrue(edit.exists(within: 5))
            edit.tap()
        }
        EditorApp.tapTool(app, id)
    }
}
