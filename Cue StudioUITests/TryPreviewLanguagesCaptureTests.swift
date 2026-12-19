//
//  TryPreviewLanguagesCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// Before you edit with a part's takes open (▶︎ beside each, "Stopped mid-sentence") and the preview of both, in each of Cue's 24 locales
/// (`LanguageCapture`). Opt-in: `TEST_RUNNER_CUE_LANGUAGES_DIR=<folder> [TEST_RUNNER_CUE_AUDIT_SIZES=…] scripts/test.sh only
/// "Cue StudioUITests/TryPreviewLanguagesCaptureTests"`; `TEST_RUNNER_CUE_REAL_TAKE=<video on the Mac>` plays that file, a little over a
/// minute long as the sample, as the newest take (a white one is the worst case for the bar and the panel). Nothing is asserted.
@MainActor
final class TryPreviewLanguagesCaptureTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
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
        for run in try LanguageCapture.runs(locale: locale, suite: "preview") { takesOfAPart(run) }
    }

    private func takesOfAPart(_ run: LanguageCapture) {
        var arguments = ["-uiTestPartsVideo", "tries", "-uiTestSampleVideo"]
        if let video = ProcessInfo.processInfo.environment["CUE_REAL_TAKE"] { arguments += ["-uiTestRealTake", video] }
        let app = run.launch(arguments)
        defer { app.terminate() }
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 30) else { return run.miss(app, "the Takes tab") }
        takes.tap()
        guard run.tap(app, app.takeRow(), "the parts video"),
              run.tap(app, app.buttons["review.editVideoButton"], "Edit video"),
              run.tap(app, app.buttons["beforeYouEdit.takes.1"], "the second part's takes") else { return }
        run.shot(app, "p01_takes-of-a-part")
        guard run.tap(app, app.buttons["beforeYouEdit.preview.3"], "▶︎") else { return }
        run.shot(app, "p02_takes-of-a-part-preview", settle: 2)
        // Paused: Play over the video.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        if !app.buttons["tryPreview.play"].exists(within: 3) { run.miss(app, "Play in the preview") }
        run.shot(app, "p03_paused")
        guard run.tap(app, app.buttons["tryPreview.next"], "Next") else { return }
        run.shot(app, "p04_next-take", settle: 2)
        let use = app.buttons["tryPreview.use"]
        guard run.tap(app, use, "Use this"), use.isGone(within: 5) else { return run.miss(app, "the list after Use this") }
        run.shot(app, "p05_chosen")
        // The trash: the toast with Undo, over the list once one take is left.
        guard run.tap(app, app.buttons["beforeYouEdit.preview.2"], "▶︎ on the other"),
              run.tap(app, app.buttons["tryPreview.delete"], "the trash") else { return }
        run.shot(app, "p06_thrown-away")
    }
}
