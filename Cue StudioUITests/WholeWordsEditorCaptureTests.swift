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

    private func open(_ run: LanguageCapture) -> XCUIApplication {
        EditorApp.open(demo: true, appLanguage: run.locale, arguments: run.size.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? [])
    }

    private func panelsAndSheets(_ run: LanguageCapture) {
        let app = open(run)
        defer { app.terminate() }
        sleep(2)
        guard tool(app, "edit") else { return run.miss(app, "Edit's clip tools") }
        for (index, id) in ["zoom", "stabilize"].enumerated() {
            guard tool(app, id) else {
                run.miss(app, id)
                continue
            }
            run.shot(app, "e0\(index + 1)_\(id)")
            tap(app, "edit.panel.apply")
        }
        if tool(app, "split") {
            tap(app, "edit.toolbar.back")
            EditorApp.mainTrack(app, at: 0.5).tap()
            if app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'edit.transition.'")).firstMatch.exists(within: 5) {
                run.shot(app, "e03_transition")
            } else {
                run.miss(app, "the transition's tiles")
            }
            tap(app, "edit.panel.apply")
        } else {
            run.miss(app, "split")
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
        let app = open(run)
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
