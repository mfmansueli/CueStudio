//
//  WholeWordsEditorCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// The editor's names drawn by `WholeWordsLabel` (one line, else two between words, else a little smaller) at each text size, in a locale
/// (`LanguageCapture`, suite `editorwords`: `TEST_RUNNER_CUE_AUDIT_SIZES_EDITORWORDS=default,UICTContentSizeCategoryAccessibilityXL,…`):
/// Zoom's and Stabilize's tiles and a transition's (`PanelTiles`), Add media's modes (`MediaModeCards`), the sound effects
/// (`SoundEffectCell`) and a B-roll's motion presets (`MotionPresetPicker`). For comparing the pictures before and after a change to the
/// label. Opt-in: `TEST_RUNNER_CUE_LANGUAGES_DIR=<folder> scripts/test.sh only "Cue StudioUITests/WholeWordsEditorCaptureTests"`;
/// nothing is asserted, a tool that doesn't come is a miss.
@MainActor
final class WholeWordsEditorCaptureTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        executionTimeAllowance = 900
    }

    func test_de() throws { try tour("de") }
    func test_en() throws { try tour("en") }
    func test_it() throws { try tour("it") }
    func test_ja() throws { try tour("ja") }

    private func tour(_ locale: String) throws {
        for run in try LanguageCapture.runs(locale: locale, suite: "editorwords") {
            panelsAndSheets(run)
            motion(run)
        }
    }

    /// The demo edit open in the editor, as `EditorApp.open` does, with Ready to travel closed when the take opens with it.
    private func open(_ run: LanguageCapture) -> XCUIApplication? {
        let app = run.launch(["-uiTestDemoEdit", "-uiTestSampleVideo"])
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 15) else {
            run.miss(app, "the Takes tab")
            return nil
        }
        takes.tap()
        guard run.tap(app, app.takeRow(), "the demo take") else { return nil }
        // A take ready to post opens Ready to travel with its networks over it, now and then a moment late: closed until the review shows.
        let edit = app.buttons["review.editButton"]
        let review = app.descendants(matching: .any)["review.controls"]
        var clear = 0
        for _ in 0..<10 where clear < 2 {
            if app.buttons["shareFlow.start"].exists {
                app.buttons["sheet.closeButton"].firstMatch.tap()
                clear = 0
            } else if app.buttons["ready.closeButton"].exists {
                app.buttons["ready.closeButton"].tap()
                clear = 0
            } else if edit.exists || review.exists {
                clear += 1
            }
            sleep(1)
        }
        guard run.tap(app, edit, "the review's Edit") else { return nil }
        guard app.buttons["edit.toolbar.edit"].exists(within: 15) else {
            run.miss(app, "the editor")
            return nil
        }
        _ = app.descendants(matching: .any)["edit.opening"].isGone(within: 8)
        return app
    }

    private func panelsAndSheets(_ run: LanguageCapture) {
        guard let app = open(run) else { return }
        defer { app.terminate() }
        sleep(2)
        guard tool(app, "edit") else { return run.miss(app, "Edit's clip tools") }
        // Zoom, Stabilize and the transition after the first clip: Edit's clip tools.
        for (index, id) in ["zoom", "stabilize", "transition"].enumerated() {
            guard tool(app, id) else {
                run.miss(app, id)
                continue
            }
            run.shot(app, "e0\(index + 1)_\(id)")
            tap(app, "edit.panel.apply")
        }
        tap(app, "edit.toolbar.back")
        if tool(app, "addMedia"), tool(app, "mediaSplit") {
            run.shot(app, "e04_media-modes", settle: 2)
            closeSheet(app)
        } else {
            run.miss(app, "Add media's modes")
        }
        tap(app, "edit.toolbar.back")
        if tool(app, "audio"), tap(app, "edit.toolbar.music") {
            let parts = app.segmentedControls["edit.addSoundPart"]
            if parts.exists(within: 3) { parts.buttons.element(boundBy: 1).tap() }
            run.shot(app, "e05_sound-effects", settle: 2)
            closeSheet(app)
        } else {
            run.miss(app, "the sound effects")
        }
    }

    /// A B-roll's Motion: its presets.
    private func motion(_ run: LanguageCapture) {
        guard let app = open(run) else { return }
        defer { app.terminate() }
        sleep(2)
        // The demo's B-roll plays from 4.2 s: the playhead goes there, and its window on the preview picks it.
        EditorApp.scrub(app, points: 250)
        guard tap(app, "edit.mediaHandle"), tool(app, "mediaMotion") else { return run.miss(app, "the B-roll's Motion") }
        run.shot(app, "e06_media-motion", settle: 2)
    }

    // MARK: - Helpers

    /// A toolbar tool, brought into reach; false when it isn't in this context.
    private func tool(_ app: XCUIApplication, _ id: String) -> Bool {
        guard app.buttons["edit.toolbar.\(id)"].exists(within: 4) else { return false }
        EditorApp.tapTool(app, id)
        return true
    }

    @discardableResult
    private func tap(_ app: XCUIApplication, _ identifier: String, within seconds: TimeInterval = 3) -> Bool {
        let button = app.buttons[identifier].firstMatch
        guard button.exists(within: seconds), button.isHittable else { return false }
        button.tap()
        return true
    }

    private func closeSheet(_ app: XCUIApplication) {
        if !tap(app, "sheet.closeButton", within: 2) { app.swipeDown() }
        sleep(1)
    }
}
