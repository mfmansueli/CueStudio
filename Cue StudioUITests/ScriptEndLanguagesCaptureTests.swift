//
//  ScriptEndLanguagesCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// 1.0.4's end of the script in each of Cue's 24 locales (`LanguageCapture`), over the stand-in camera on a white scene: a Reels script
/// (no length goal to ask about first, `ScriptEndUITests`) read to its end in one take, the countdown on the recording card, then the take's
/// review with the tip that says once where to change it. Its own suite so a parallel run gives it a simulator beside the parts' walk.
/// Opt-in: `TEST_RUNNER_CUE_LANGUAGES_DIR=<folder> [TEST_RUNNER_CUE_AUDIT_SIZES=…] scripts/test.sh only
/// "Cue StudioUITests/ScriptEndLanguagesCaptureTests"`; nothing is asserted.
@MainActor
final class ScriptEndLanguagesCaptureTests: XCTestCase {
    /// A sample Reels script.
    private static let script = "Unboxing the Lumen desk lamp"

    override func setUpWithError() throws {
        continueAfterFailure = true
        // The script read in real time, at two text sizes: past the plan's 300 s.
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

    private func walk(_ locale: String) throws {
        for run in try LanguageCapture.runs(locale: locale, suite: "scriptEnd") {
            countdownAndTip(run)
        }
    }

    private func countdownAndTip(_ run: LanguageCapture) {
        let app = run.launch(["-uiTestDemoCamera", "-uiTestCameraScene", "FFFFFF"])
        defer { app.terminate() }
        guard run.openScript(app, titled: Self.script) else { return }
        guard run.tap(app, app.buttons["detail.recordButton"], "the script page's Record") else { return }
        let record = app.buttons["prompter.recordButton"]
        guard record.waitForHittable(timeout: 10) else { return run.miss(app, "Record (Reels)") }
        record.tap()
        guard app.element("prompter.recordingBadge").exists(within: 15) else { return run.miss(app, "the Reels take") }
        guard app.element("prompter.scriptEndLine").exists(within: 90) else {
            return run.miss(app, "the countdown at the script's end (Reels)")
        }
        run.shot(app, "a12_script-end-countdown", settle: 0)
        guard app.buttons["review.backButton"].waitForHittable(timeout: 20) else { return run.miss(app, "the review after the countdown") }
        if app.element("scriptEnd.tip").exists(within: 10) {
            run.shot(app, "a13_script-end-tip")
        } else {
            run.miss(app, "the script-end tip")
        }
    }
}
