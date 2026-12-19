//
//  PartsRecorderLanguagesCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// 1.0.4's recorder in parts in each of Cue's 24 locales (the 20 languages and es-419, pt-PT, en-GB, fr-CA), over the stand-in camera on a
/// white scene (its worst case): Part 1 is in (the strip, Redo this part), "Part 2" beside REC, Part 2 is in, From where this take started,
/// "Part 2 again", Part 2 redone, the script's end (a TikTok video short of 1:00 asks first), the last part's review, All 3 parts are in
/// with Done · Edit video · 3 parts, and Before you edit. The countdown at the script's end has its own suite
/// (`ScriptEndLanguagesCaptureTests`). Opt-in (`LanguageCapture`): `TEST_RUNNER_CUE_LANGUAGES_DIR=<folder>
/// [TEST_RUNNER_CUE_AUDIT_SIZES=default,UICTContentSizeCategoryAccessibilityXXXL] scripts/test.sh only
/// "Cue StudioUITests/PartsRecorderLanguagesCaptureTests"`; nothing is asserted.
@MainActor
final class PartsRecorderLanguagesCaptureTests: XCTestCase {
    /// A sample script with no takes yet (`TakeContinuationUITests`).
    private static let script = "Oat & Co. · sponsored read"
    /// Where each part is paused, in percent of the text (`LanguageCapture.letTheTextReach`): both in the script's long second sentence,
    /// part 2 (and its redo) further on, so it has words of its own beyond part 1's and stays short of "Watch this pour." (61 %).
    private static let partOneStops = 30
    private static let partTwoStops = 50

    override func setUpWithError() throws {
        continueAfterFailure = true
        // Three parts in real time, at two text sizes: past the plan's 300 s.
        executionTimeAllowance = 600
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

    // MARK: - Walk

    private func walk(_ locale: String) throws {
        for run in try LanguageCapture.runs(locale: locale, suite: "recorder") {
            walk(run)
        }
    }

    private func walk(_ run: LanguageCapture) {
        let app = run.launch(["-uiTestDemoCamera", "-uiTestCameraScene", "FFFFFF"])
        defer { app.terminate() }
        guard run.openScript(app, titled: Self.script) else { return }
        guard run.tap(app, app.buttons["detail.recordButton"], "the script page's Record") else { return }
        guard recordPart(app, run, stopsAt: Self.partOneStops) else { return run.miss(app, "part 1") }
        run.shot(app, "a01_part1-in")
        guard recordPart(app, run, stopsAt: Self.partTwoStops, titleShot: "a02_part2-recording") else { return run.miss(app, "part 2") }
        run.shot(app, "a03_part2-in")
        if run.tap(app, app.buttons["prompter.continuation.redo"], "Redo this part", timeout: 5, scrolls: false) {
            run.shot(app, "a04_redo-waits")
            if recordPart(app, run, stopsAt: Self.partTwoStops, titleShot: "a05_part2-again-recording") {
                run.shot(app, "a06_part2-redone")
            } else {
                run.miss(app, "part 2 again")
            }
        }
        recordToTheEnd(app, run)
    }

    /// The rest of the script: the countdown at its end, the review of that last part (the tip says once where to change it), back to
    /// All 3 parts are in, and Done's Before you edit.
    private func recordToTheEnd(_ app: XCUIApplication, _ run: LanguageCapture) {
        let record = app.buttons["prompter.recordButton"]
        guard record.waitForHittable(timeout: 10) else { return run.miss(app, "Record for the rest") }
        record.tap()
        guard app.element("prompter.recordingBadge").exists(within: 15) else { return run.miss(app, "the last part") }
        sleep(3)
        run.shot(app, "a07a_part3-recording", settle: 0)
        // A TikTok video still short of 1:00 asks first at the script's end (Stop anyway), as Stop does; past it, the countdown.
        let line = app.element("prompter.scriptEndLine")
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        let back = app.buttons["review.backButton"]
        var deadline = Date().addingTimeInterval(90)
        var counted = false, warned = false
        while Date() < deadline, !back.exists {
            if !counted, line.exists {
                counted = true
                run.shot(app, "a07_script-end-countdown", settle: 0)
            }
            if !warned, stopAnyway.exists {
                warned = true
                run.shot(app, "a07b_stop-warning")
                stopAnyway.tap()
            }
            _ = back.waitForExistence(timeout: 1)
        }
        if !back.exists {
            // Nothing at the end after 90 s: what the screen shows, then Stop by hand.
            run.shot(app, "a07x_no-end-after-90s")
            run.miss("the script's end: no countdown, no Stop anyway, no review after 90 s")
            if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
            if record.waitForHittable(timeout: 5) { record.tap() }
            deadline = Date().addingTimeInterval(20)
            while Date() < deadline, !back.exists {
                if stopAnyway.exists { stopAnyway.tap() }
                _ = back.waitForExistence(timeout: 1)
            }
        }
        guard back.waitForHittable(timeout: 10) else { return run.miss(app, "the last part's review") }
        _ = app.element("scriptEnd.tip").exists(within: 5)
        run.shot(app, "a08_last-part-review")
        back.tap()
        let done = app.buttons["prompter.continuation.done"]
        guard done.exists(within: 10) else { return run.miss(app, "All parts are in") }
        run.shot(app, "a09_all-parts-in")
        guard run.tap(app, done, "Done · Edit video", scrolls: false) else { return }
        guard app.buttons["beforeYouEdit.edit"].exists(within: 15) else { return run.miss(app, "Before you edit") }
        run.shot(app, "a10_before-you-edit")
        let sheet = app.element("beforeYouEdit.sheet")
        if sheet.exists { sheet.swipeUp() } else { app.swipeUp() }
        run.shot(app, "a11_before-you-edit-scrolled")
    }

    /// A take long enough to pass a sentence, stopped inside the script: the camera stays and the card says the part is in. With
    /// `titleShot`, a picture of the take's title beside REC while it records.
    /// The compact bar's ⏸: the text waits where it is and the take goes on. The lowest of the Play buttons: the panel's own, hidden
    /// above the bar, can count as hittable.
    private func pauseTheText(_ app: XCUIApplication) {
        let plays = app.buttons.matching(identifier: "prompter.playButton")
        guard plays.firstMatch.exists(within: 5) else { return }
        let pause = plays.allElementsBoundByIndex.filter(\.isHittable).max { $0.frame.minY < $1.frame.minY } ?? plays.firstMatch
        pause.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
    }

    private func recordPart(_ app: XCUIApplication, _ run: LanguageCapture, stopsAt percent: Int, titleShot: String? = nil) -> Bool {
        let record = app.buttons["prompter.recordButton"]
        guard record.waitForHittable(timeout: 10) else { return false }
        record.tap()
        guard app.element("prompter.recordingBadge").exists(within: 15) else { return false }
        // On its words, then ⏸, so the part ends inside the script however fast or slow the run: a part that reads to the end warns that
        // the video is short instead of stopping (German, 19/12/2026), and one stopped past its sentence is a second try of the part before.
        let stop = "\(titleShot ?? "part 1") at \(percent)% of the text"
        guard run.letTheTextReach(percent, app, stop) else { return false }
        pauseTheText(app)
        guard run.textWaits(past: percent, app, stop) else { return false }
        if let titleShot {
            if app.element("prompter.recordingTitle").exists { run.shot(app, titleShot, settle: 0) } else { run.miss(titleShot) }
        }
        if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
        guard record.waitForHittable(timeout: 5) else { return false }
        record.tap()
        return app.staticTexts["prompter.continuation"].exists(within: 20)
    }
}
