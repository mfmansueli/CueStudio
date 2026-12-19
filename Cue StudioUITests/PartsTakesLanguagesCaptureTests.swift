//
//  PartsTakesLanguagesCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// 1.0.4's screens around a video in parts in each of Cue's 24 locales (`LanguageCapture`). One part so far: "Text paused · tap ▶ to go
/// on" while the voice goes on, the ⤒ menu (New video, Back to the top), the script page's Continue, its Scripts row, its Takes card in both
/// layouts and the card's menu, the part's review (Next part, Edit video · 1 part), its Before you edit (Not recorded beside Record),
/// Next part's "Picking up where you stopped", and another network's toast. Two parts never put together (`-uiTestPartsVideo`): Takes'
/// To finish and Shared, a network with nothing in it, the search with and without a match, a part's review (In your video, Kept in Takes,
/// Edit video · 2 parts, Marked as best) and Before you edit. Opt-in: `TEST_RUNNER_CUE_LANGUAGES_DIR=<folder> [TEST_RUNNER_CUE_AUDIT_SIZES=…]
/// scripts/test.sh only "Cue StudioUITests/PartsTakesLanguagesCaptureTests"`; nothing is asserted.
@MainActor
final class PartsTakesLanguagesCaptureTests: XCTestCase {
    /// A sample script with no takes yet (`TakeContinuationUITests`).
    private static let script = "Oat & Co. · sponsored read"
    /// Where each part is paused, in percent of the text (`letTheTextReach`): both in the script's second sentence, part 2 further on,
    /// short of "Watch this pour." (61 %), which stays Not recorded in Before you edit.
    private static let partOneStops = 30
    private static let partTwoStops = 50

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

    /// Back to the top from the ⤒ menu, then Close straight away: the toast "Back to the top" and where it sits over the camera's bar.
    func test_backToTheTop_en() throws { try backToTheTopThenClose("en") }
    func test_backToTheTop_nl() throws { try backToTheTopThenClose("nl") }

    private func walk(_ locale: String) throws {
        for run in try LanguageCapture.runs(locale: locale, suite: "takes") {
            onePartSoFar(run)
            partsNeverPutTogether(run)
        }
    }

    // MARK: - Back to the top, then Close

    private func backToTheTopThenClose(_ locale: String) throws {
        for run in try LanguageCapture.runs(locale: locale, suite: "takes") {
            let app = run.launch(["-uiTestDemoCamera", "-uiTestCameraScene", "FFFFFF", "-uiTestDemoVoice"])
            defer { app.terminate() }
            guard run.openScript(app, titled: Self.script),
                  run.tap(app, app.buttons["detail.recordButton"], "the script page's Record") else { continue }
            let record = app.buttons["prompter.recordButton"]
            guard record.waitForHittable(timeout: 10) else { run.miss(app, "recorder"); continue }
            record.tap()
            guard app.element("prompter.recordingBadge").exists(within: 15) else { run.miss(app, "the first take"); continue }
            sleep(5)
            pauseTheText(app, run, shot: nil)
            if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
            guard record.waitForHittable(timeout: 5) else { run.miss(app, "Stop"); continue }
            record.tap()
            guard app.staticTexts["prompter.continuation"].exists(within: 20) else { run.miss(app, "Part 1 is in"); continue }
            let menu = app.buttons.matching(identifier: "prompter.topMenu").element(boundBy: 0)
            guard menu.exists(within: 5) else { run.miss(app, "the ⤒ menu"); continue }
            menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let newVideo = app.buttons["prompter.newVideo"]
            guard newVideo.exists(within: 5) else { run.miss(app, "New video in the ⤒ menu"); continue }
            // Back to the top is the item right above New video.
            newVideo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -30)).tap()
            run.shot(app, "p01_back-to-the-top", settle: 0)
            // Where a finger would: the toast may be over the button.
            let close = app.buttons["prompter.closeButton"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            close.tap()
            let page = app.buttons["detail.recordButton"]
            if page.waitForHittable(timeout: 6) { run.shot(app, "p02_closed"); continue }
            run.shot(app, "p02_close-did-nothing", settle: 0)
            sleep(4)
            close.tap()
            if page.waitForHittable(timeout: 6) { run.shot(app, "p03_closed-the-second-time") } else { run.miss(app, "the script page after Close twice") }
        }
    }

    // MARK: - One part so far

    private func onePartSoFar(_ run: LanguageCapture) {
        // The stand-in microphone hears someone speaking: the text paused mid-take says so.
        let app = run.launch(["-uiTestDemoCamera", "-uiTestCameraScene", "FFFFFF", "-uiTestDemoVoice"])
        defer { app.terminate() }
        guard run.openScript(app, titled: Self.script) else { return }
        guard run.tap(app, app.buttons["detail.recordButton"], "the script page's Record") else { return }
        let record = app.buttons["prompter.recordButton"]
        guard record.waitForHittable(timeout: 10) else { return run.miss(app, "recorder") }
        record.tap()
        guard app.element("prompter.recordingBadge").exists(within: 15) else { return run.miss(app, "the first take") }
        // Inside its second sentence: part 2 then reads that sentence again from its start, with the rest of the script ahead of it.
        guard letTheTextReach(Self.partOneStops, app, run, "part 1 at \(Self.partOneStops)% of the text") else { return }
        pauseTheText(app, run)
        if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
        guard record.waitForHittable(timeout: 5) else { return run.miss(app, "Stop") }
        record.tap()
        guard app.staticTexts["prompter.continuation"].exists(within: 20) else {
            run.shot(app, "b01x_no-part-1-card")
            return run.miss(app, "Part 1 is in")
        }
        topMenu(app, run)
        guard run.tap(app, app.buttons["prompter.closeButton"], "the recorder's close", scrolls: false) else { return }
        guard app.buttons["detail.recordButton"].waitForHittable(timeout: 10) else { return run.miss(app, "the script page after a part") }
        run.shot(app, "b03_page-continue")
        app.pageBackButton.tap()
        run.shot(app, "b04_scripts-row")
        takesOfOnePart(app, run)
    }

    /// The compact bar's ⏸ while the take records and the voice goes on: the line on the recording card.
    /// The lowest of the Play buttons is the compact bar's: the panel's own, hidden above it, can count as hittable. Without a picture to
    /// take, no blind tap after it either: one in the middle of the open panel landed on ⤒, the take read the script from the top again and
    /// became a whole one (German at the largest size, 19/12/2026).
    private func pauseTheText(_ app: XCUIApplication, _ run: LanguageCapture, shot: String? = "b01_text-paused") {
        let plays = app.buttons.matching(identifier: "prompter.playButton")
        guard plays.firstMatch.exists(within: 5) else { return run.miss(app, "the text's Pause") }
        let pause = plays.allElementsBoundByIndex.filter(\.isHittable).max { $0.frame.minY < $1.frame.minY } ?? plays.firstMatch
        pause.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard let shot else {
            sleep(1)
            return
        }
        let hint = app.element("prompter.textPausedLine")
        if !hint.exists(within: 10) { app.buttons["prompter.showControlsArea"].tap() }
        if !hint.exists(within: 10) { return run.miss(app, "Text paused · tap ▶ to go on") }
        run.shot(app, shot, settle: 0)
    }

    /// How far the text has scrolled, in percent: the script's own value ("45 %", "%45", or with direction marks around the sign, by
    /// locale). Nil while it isn't there.
    private func textProgress(_ app: XCUIApplication) -> Int? {
        let text = app.element("prompter.text")
        guard text.exists, let value = text.value as? String else { return nil }
        return Int(value.filter { $0.isASCII && $0.isNumber })
    }

    /// The text scrolls until `percent` of it is on the guide, so a part stops where the walk wants it however slow the run. A fixed
    /// wait (7 s) let part 1 read all of its second sentence once in about 70 walks (Vietnamese, 19/12/2026): part 2, with only the last
    /// lines left, reached the script's end before its Pause, which then was ▶, and the text started over from the top. The take covered
    /// the script from the top, a whole one: its review opened on Pick your best take instead of Part 2 is in. False, with a miss, when
    /// it never gets there.
    private func letTheTextReach(_ percent: Int, _ app: XCUIApplication, _ run: LanguageCapture, _ what: String) -> Bool {
        if waitUntil(30, { (textProgress(app) ?? 0) >= percent }) { return true }
        run.miss(app, what)
        return false
    }

    /// The ⤒ menu once the video has a take: New video (Same script, a separate video) and Back to the top.
    private func topMenu(_ app: XCUIApplication, _ run: LanguageCapture) {
        let menu = app.buttons.matching(identifier: "prompter.topMenu").element(boundBy: 0)
        guard menu.exists(within: 5) else { return run.miss(app, "the ⤒ menu") }
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard app.buttons["prompter.newVideo"].exists(within: 5) else { return run.miss(app, "New video in the ⤒ menu") }
        run.shot(app, "b02_top-menu")
        // Outside the menu, on the parts card's words: at the largest sizes the menu reaches the middle of the screen, where a tap chose
        // Back to the top (Dutch, 19/12/2026).
        let card = app.staticTexts["prompter.continuation"]
        (card.exists ? card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            : app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))).tap()
        _ = app.buttons["prompter.newVideo"].isGone(within: 5)
    }

    /// Takes with the video of one part: its card in both layouts, the card's menu, its review, and Next part back to the camera.
    private func takesOfOnePart(_ app: XCUIApplication, _ run: LanguageCapture) {
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 10) else { return run.miss(app, "the Takes tab") }
        takes.tap()
        let card = app.takeRow(titled: "Oat & Co.")
        guard card.exists(within: 10) else { return run.miss(app, "the card of the video in parts") }
        run.shot(app, "b05_takes-one-part")
        card.press(forDuration: 1.2)
        run.shot(app, "b06_card-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
        sleep(1)
        let layouts = app.segmentedControls["takes.layout"]
        if layouts.exists(within: 3) {
            layouts.buttons.element(boundBy: 1).tap()
            run.shot(app, "b07_takes-one-part-other-layout")
            layouts.buttons.element(boundBy: 0).tap()
        } else {
            run.miss(app, "takes.layout")
        }
        guard run.tap(app, app.takeRow(titled: "Oat & Co."), "the card") else { return }
        guard app.buttons["review.backButton"].exists(within: 10) else { return run.miss(app, "the part's review") }
        run.shot(app, "b08_one-part-review", settle: 2)
        guard run.tap(app, app.buttons["review.nextPartButton"], "Next part") else { return }
        guard app.staticTexts["prompter.continuation"].exists(within: 10) else { return run.miss(app, "Picking up where you stopped") }
        run.shot(app, "b09_picking-up")
        guard twoPartsAndOneToRecord(app, run) else { return }
        // Another network starts a video of its own: the toast says so.
        guard run.tap(app, app.buttons["prompter.aspectButton"], "the network button", scrolls: false) else { return }
        guard run.tap(app, app.buttons["destination.youtube"], "YouTube", timeout: 5) else { return }
        if app.element("toast").exists(within: 5) { run.shot(app, "b10_toast-own-video") } else { run.miss(app, "another network's toast") }
    }

    /// A second part, stopped inside the script: the card and the review of a video apart with the rest still to record (Edit video ·
    /// 2 parts, Record the rest), and its Before you edit, where that stretch says Not recorded beside its Record. Ends back on the camera.
    private func twoPartsAndOneToRecord(_ app: XCUIApplication, _ run: LanguageCapture) -> Bool {
        guard recordPartTwo(app, run) else { return false }
        guard run.tap(app, app.buttons["prompter.closeButton"], "the recorder's close", scrolls: false) else { return false }
        let back = app.buttons["review.backButton"]
        if back.exists(within: 3) { back.tap() }
        let card = app.takeRow(titled: "Oat & Co.")
        if !card.exists(within: 5) {
            app.cueTabs.element(boundBy: 1).tap()
        }
        guard card.exists(within: 10) else { run.miss(app, "the card of two parts"); return false }
        run.shot(app, "b09b_takes-two-parts")
        guard run.tap(app, card, "the card of two parts") else { return false }
        guard back.exists(within: 10) else { run.miss(app, "the review of two parts"); return false }
        run.shot(app, "b09c_two-parts-review", settle: 2)
        let cancel = app.buttons["beforeYouEdit.cancel"]
        if run.tap(app, app.buttons["review.editVideoButton"], "Edit video · 2 parts"), cancel.exists(within: 10) {
            run.shot(app, "b09d_before-you-edit-not-recorded")
            let sheet = app.element("beforeYouEdit.sheet")
            if sheet.exists { sheet.swipeUp() } else { app.swipeUp() }
            // Until Record › on the part not recorded is above Edit video, pinned at the bottom (at the largest size it was under it).
            let record = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'beforeYouEdit.record.'")).firstMatch
            let edit = app.buttons["beforeYouEdit.edit"]
            for _ in 0..<3 where record.exists && edit.exists && record.frame.maxY > edit.frame.minY {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                    .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)),
                           withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            run.shot(app, "b09e_before-you-edit-not-recorded-scrolled")
            cancel.tap()
            _ = cancel.isGone(within: 5)
        } else {
            run.miss(app, "Before you edit with a part not recorded")
        }
        guard run.tap(app, app.buttons["review.nextPartButton"], "Record the rest") else { return false }
        guard app.staticTexts["prompter.continuation"].exists(within: 10) else { run.miss(app, "the camera after Record the rest"); return false }
        return true
    }

    /// Part 2, from the sentence where part 1 stopped, stopped further on inside the script: Part 2 is in, on the camera.
    private func recordPartTwo(_ app: XCUIApplication, _ run: LanguageCapture) -> Bool {
        let record = app.buttons["prompter.recordButton"]
        guard record.waitForHittable(timeout: 10) else { run.miss(app, "Record part 2"); return false }
        record.tap()
        guard app.element("prompter.recordingBadge").exists(within: 15) else { run.miss(app, "part 2"); return false }
        // Paused inside the script, past where part 1 stopped: reaching its end makes the video whole and opens its review.
        guard letTheTextReach(Self.partTwoStops, app, run, "part 2 at \(Self.partTwoStops)% of the text") else { return false }
        // A text already stopped at its end would take the Pause as ▶ and start over from the top, a whole take (`letTheTextReach`).
        guard (textProgress(app) ?? 0) < 100 else { run.miss(app, "part 2 at the script's end before Pause"); return false }
        pauseTheText(app, run, shot: nil)
        if !record.waitForHittable(timeout: 1) { app.buttons["prompter.showControlsArea"].tap() }
        guard record.waitForHittable(timeout: 5) else { run.miss(app, "Stop part 2"); return false }
        record.tap()
        guard app.staticTexts["prompter.continuation"].exists(within: 20) else { run.miss(app, "Part 2 is in"); return false }
        return true
    }

    // MARK: - Two parts never put together

    private func partsNeverPutTogether(_ run: LanguageCapture) {
        let app = run.launch(["-uiTestPartsVideo", "plain"])
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 15) else { return run.miss(app, "the Takes tab (parts video)") }
        takes.tap()
        guard app.takeRow().exists(within: 10) else { return run.miss(app, "the parts video in Takes") }
        run.shot(app, "c01_takes-to-finish")
        let shelf = app.segmentedControls["takes.shelf"]
        if shelf.exists(within: 3) {
            shelf.buttons.element(boundBy: 1).tap()
            run.shot(app, "c02_takes-shared")
            shelf.buttons.element(boundBy: 0).tap()
        } else {
            run.miss(app, "takes.shelf")
        }
        emptyNetwork(app, run)
        search(app, run)
        app.terminate()
        review(run)
    }

    /// A network with no video to finish: its empty half and Show all networks.
    private func emptyNetwork(_ app: XCUIApplication, _ run: LanguageCapture) {
        let linkedIn = app.buttons["takes.platform.linkedin"]
        if !linkedIn.exists(within: 2) {
            let chosen = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.platform.'")).firstMatch
            guard chosen.exists(within: 5) else { return run.miss(app, "the network chips") }
            chosen.tap()
        }
        guard linkedIn.exists(within: 5) else { return run.miss(app, "the LinkedIn chip") }
        linkedIn.waitUntilStill()
        linkedIn.tap()
        run.shot(app, "c03_takes-empty-network")
        let all = app.buttons["takes.platform.all"]
        if !all.exists(within: 2) { linkedIn.tap() }
        if all.exists(within: 5) {
            all.waitUntilStill()
            all.tap()
        }
    }

    /// The magnifier's field: a title found, and none.
    private func search(_ app: XCUIApplication, _ run: LanguageCapture) {
        guard run.tap(app, app.buttons["takes.searchButton"], "Takes' magnifier") else { return }
        let field = app.descendants(matching: .any)["takes.search"].searchFields.firstMatch
        guard field.exists(within: 5) else { return run.miss(app, "Takes' search field") }
        field.typeText("morning")
        run.shot(app, "c04_search-found")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "zzzz")
        run.shot(app, "c05_search-none")
    }

    /// A part's review (In your video, Kept in Takes, Edit video · 2 parts), Marked as best, and Before you edit.
    private func review(_ run: LanguageCapture) {
        let app = run.launch(["-uiTestPartsVideo", "plain"])
        let takes = app.cueTabs.element(boundBy: 1)
        guard takes.exists(within: 15) else { return run.miss(app, "the Takes tab (review)") }
        takes.tap()
        guard run.tap(app, app.takeRow(), "the parts video") else { return }
        guard app.element("review.keptInTakes").exists(within: 10) else { return run.miss(app, "Kept in Takes") }
        run.shot(app, "c06_part-review", settle: 2)
        // The summary's details: the line under "TikTok · 2 parts · 2:15".
        if run.tap(app, app.buttons["review.summary"], "the review's summary", timeout: 3) {
            run.shot(app, "c06b_review-details")
            app.buttons["review.summary"].tap()
        }
        app.swipeUp()
        run.shot(app, "c07_part-review-scrolled")
        app.swipeDown()
        let best = app.buttons["review.bestButton"]
        if best.exists(within: 2), best.isHittable {
            best.tap()
            if app.element("toast").exists(within: 5) { run.shot(app, "c08_toast-marked-as-best") } else { run.miss(app, "Marked as best") }
        } else {
            run.miss(app, "review.bestButton")
        }
        guard run.tap(app, app.buttons["review.editVideoButton"], "Edit video · 2 parts") else { return }
        guard app.buttons["beforeYouEdit.cancel"].exists(within: 10) else { return run.miss(app, "Before you edit (parts video)") }
        run.shot(app, "c09_before-you-edit")
        let sheet = app.element("beforeYouEdit.sheet")
        if sheet.exists { sheet.swipeUp() } else { app.swipeUp() }
        run.shot(app, "c10_before-you-edit-scrolled")
    }
}
