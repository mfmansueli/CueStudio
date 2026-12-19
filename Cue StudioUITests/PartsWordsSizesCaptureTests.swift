//
//  PartsWordsSizesCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// The words of the review's buttons and of Before you edit's Record › at each text size, in each of Cue's 24 locales (`LanguageCapture`,
/// suite `words`: `TEST_RUNNER_CUE_AUDIT_SIZES_WORDS=default,UICTContentSizeCategoryAccessibilityM,…`). A video in parts with its middle
/// not recorded (`-uiTestPartsVideo missing`): a part's review (Next part · Retake) and Before you edit down to Record ›; then a whole
/// take's review (Edit · Retake · Save · Script). Opt-in like the other language pictures: `TEST_RUNNER_CUE_LANGUAGES_DIR=<folder>
/// scripts/test.sh only "Cue StudioUITests/PartsWordsSizesCaptureTests"`; nothing is asserted (the pictures and their hierarchies say
/// whether a word was split).
@MainActor
final class PartsWordsSizesCaptureTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        executionTimeAllowance = 900
    }

    func test_ar() throws { try walk("ar") }
    func test_da() throws { try walk("da") }
    func test_de() throws { try walk("de") }
    func test_en() throws { try walk("en") }
    func test_enGB() throws { try walk("en-GB") }
    func test_es() throws { try walk("es") }
    func test_es419() throws { try walk("es-419") }
    func test_fr() throws { try walk("fr") }
    func test_frCA() throws { try walk("fr-CA") }
    func test_hi() throws { try walk("hi") }
    func test_id() throws { try walk("id") }
    func test_it() throws { try walk("it") }
    func test_ja() throws { try walk("ja") }
    func test_ko() throws { try walk("ko") }
    func test_nb() throws { try walk("nb") }
    func test_nl() throws { try walk("nl") }
    func test_pt() throws { try walk("pt") }
    func test_ptPT() throws { try walk("pt-PT") }
    func test_sv() throws { try walk("sv") }
    func test_th() throws { try walk("th") }
    func test_tr() throws { try walk("tr") }
    func test_vi() throws { try walk("vi") }
    func test_zhHans() throws { try walk("zh-Hans") }
    func test_zhHant() throws { try walk("zh-Hant") }

    private func walk(_ locale: String) throws {
        for run in try LanguageCapture.runs(locale: locale, suite: "words") {
            partsWithOneToRecord(run)
            wholeTake(run)
        }
    }

    /// A part's review (Next part · Retake, Edit video · 2 parts), then Before you edit down to the part not recorded.
    private func partsWithOneToRecord(_ run: LanguageCapture) {
        let app = run.launch(["-uiTestPartsVideo", "missing"])
        defer { app.terminate() }
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 15) else { return run.miss(app, "the Takes tab (parts video)") }
        takes.tap()
        guard run.tap(app, app.takeRow(), "the parts video") else { return }
        let editVideo = app.buttons["review.editVideoButton"]
        guard app.element("review.keptInTakes").exists(within: 10) || editVideo.exists else { return run.miss(app, "the part's review") }
        reveal(app, app.buttons["review.nextPartButton"])
        run.shot(app, "w01_part-review", settle: 2)
        guard run.tap(app, editVideo, "Edit video · 2 parts") else { return }
        guard app.buttons["beforeYouEdit.cancel"].exists(within: 10) else { return run.miss(app, "Before you edit") }
        run.shot(app, "w02_before-you-edit")
        let record = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'beforeYouEdit.record.'")).firstMatch
        // The sheet opens at half height at the larger sizes, and its list builds a row only as it comes near: dragged up until Record › is
        // above Edit video, pinned at the bottom.
        let pinned = app.buttons["beforeYouEdit.edit"]
        for _ in 0..<6 where !record.exists || (pinned.exists && record.frame.maxY > pinned.frame.minY - 4) { drag(app) }
        guard record.exists(within: 2) else { return run.miss(app, "Record › on the part not recorded") }
        run.shot(app, "w03_before-you-edit-record")
    }

    /// A whole take's review: Edit · Retake, and Save · Script brought up when they are below the screen (two by two at the larger sizes).
    private func wholeTake(_ run: LanguageCapture) {
        let app = run.launch(["-uiTestSampleVideo"])
        defer { app.terminate() }
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 15) else { return run.miss(app, "the Takes tab (whole take)") }
        takes.tap()
        guard run.tap(app, app.takeRow(), "a whole take") else { return }
        // A take ready to post opens Ready to travel, its networks over it: both closed, back to the review.
        if app.buttons["shareFlow.start"].exists(within: 4) { app.buttons["sheet.closeButton"].firstMatch.tap() }
        let ready = app.buttons["ready.closeButton"]
        if ready.exists(within: 3) {
            ready.tap()
            _ = ready.isGone(within: 5)
        }
        let edit = app.buttons["review.editButton"]
        guard app.buttons["review.retakeButton"].exists(within: 10) else { return run.miss(app, "the review's buttons") }
        reveal(app, edit)
        guard edit.exists else { return run.miss(app, "the review's Edit") }
        run.shot(app, "w04_review", settle: 2)
        let save = app.buttons["review.saveButton"]
        if save.exists, save.frame.maxY > app.frame.maxY - 8 {
            reveal(app, save)
            run.shot(app, "w05_review-second-row")
        }
    }

    /// Drags the screen up (slowly, so nothing is tapped) until `element` is whole above the bottom edge (a lazy grid builds it only as it
    /// comes near).
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement) {
        for _ in 0..<5 where !element.exists || element.frame.maxY > app.frame.maxY - 8 { drag(app) }
    }

    private func drag(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(
                forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)), withVelocity: .slow,
                thenHoldForDuration: 0.3
            )
    }
}
