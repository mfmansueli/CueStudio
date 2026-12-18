//
//  PartsSituationsDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The situation map of recording in parts (reports/plano-1-0-3/SITUACOES-GRAVAR-EM-PARTES.md, M1–M19) walked as a creator walks it, on a
/// real camera and in memory (nothing stays on the phone, Photos is never touched, the share sheet is the test's own): a part's review and
/// Share while the parts are apart (M6, M8, M15, M19, decision B), the video in Takes (M16, Record what's left, M12), the length goal
/// across parts (M1, decision G) and New video in the middle of the parts (M11). Each step leaves a picture and its hierarchy, and the
/// log prints what the creator reads as `PARTS MAP · …`.
/// Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_PARTS_QA=1 scripts/test.sh device-ui PartsSituationsDeviceUITests[/test]` (Ajustes › Desenvolvedor ›
/// Enable UI Automation).
@MainActor
final class PartsSituationsDeviceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        guard ProcessInfo.processInfo.environment["CUE_PARTS_QA"] != nil else {
            throw XCTSkip("Only on a phone whose owner agreed: TEST_RUNNER_CUE_PARTS_QA=1")
        }
        executionTimeAllowance = 600
    }

    // MARK: - A part's review

    /// Two parts, then the last part's review while the parts are apart: its title, its tiles, no Suggest best (M15), Share sends the whole
    /// video or asks to put the parts together (M6), and deleting the part says so without a take number (M19), with Undo.
    func testAPartsReviewWhileThePartsAreApart() {
        var driver = PrompterDriver.openRecorder(extra: ["-uiTestFakeShareSheet"])
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1", seconds: 4)
        driver.recordAPart("part 2", seconds: 4)
        describeCamera(app, "two parts in")
        let lastTake = app.buttons["prompter.lastTakeButton"]
        XCTAssertTrue(lastTake.waitForHittable(timeout: 10), "no Last take on the camera after two parts")
        lastTake.tap()
        let back = app.buttons["review.backButton"]
        XCTAssertTrue(back.waitForHittable(timeout: 20), "no review of the part")
        describeReview(app, "part 2's review")
        let suggest = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Suggest best'")).firstMatch
        XCTAssertFalse(suggest.exists, "a part's review offers Suggest best (M15)")
        let fit = app.element("review.lengthFit")
        say("length fit: '\(fit.exists ? fit.label : "-")'")
        // Share while the parts are apart: the whole video (Before you edit) or "Put your parts together first", never the part alone.
        let share = app.buttons["review.shareButton"]
        if share.waitForHittable(timeout: 5) {
            say("Share on a part reads '\(share.label)'")
            share.tap()
            let toast = app.staticTexts.matching(identifier: "toast").firstMatch
            let together = app.element("beforeYouEdit.sheet")
            let alone = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'shareFlow.start', 'ready.sheet'}")).firstMatch
            _ = together.exists(within: 8) || toast.exists
            shot(app, "Share on a part")
            say("Share on a part: toast '\(toast.exists ? toast.label : "-")' · before you edit \(together.exists) · share of the part \(alone.exists)")
            XCTAssertFalse(alone.exists, "Share sent a part alone as the video (M6)")
            XCTAssertTrue(together.exists || toast.label.contains("together"), "Share on a part neither puts the parts together nor says so")
            if together.exists { closeSheet(app) }
            _ = back.waitForHittable(timeout: 10)
        } else {
            say("no Share on a part's review: \(visibleButtons(app))")
        }
        // Delete the part, then Undo.
        let delete = app.buttons["review.deleteButton"]
        guard delete.waitForHittable(timeout: 10) else {
            say("no Delete on a part's review")
            return
        }
        delete.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).allElementsBoundByIndex.last { $0.isHittable && $0.identifier != "review.deleteButton" }
        confirm?.tap()
        // The toast can be in the tree twice (over the review and under it): the first says it.
        let toast = app.staticTexts.matching(identifier: "toast").firstMatch
        let said = toast.exists(within: 5) ? toast.label : "-"
        shot(app, "a part deleted")
        say("deleting a part says '\(said)'")
        XCTAssertNil(said.range(of: #"\b[Tt]ake \d"#, options: .regularExpression), "a toast names the take by number (M19): \(said)")
        let undo = app.buttons.matching(NSPredicate(format: "label == 'Undo'")).allElementsBoundByIndex.first { $0.isHittable }
        if let undo {
            undo.tap()
            sleep(2)
            describeReview(app, "after Undo")
        } else {
            say("no Undo after deleting a part")
        }
        if back.exists { back.tap() }
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "‹ from the part's review isn't the camera")
        describeCamera(app, "back in the camera")
    }

    // MARK: - Takes

    /// Two parts, then Takes: the video's card reads "Put together" to VoiceOver, its menu has Record what's left and no Mark as best
    /// (M16), and Record what's left opens the camera after the parts (M12).
    func testTheVideoInPartsInTakes() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1", seconds: 4)
        driver.recordAPart("part 2", seconds: 4)
        let after = driver.read("after part 2")
        openTakes(app)
        let row = app.takeRow()
        XCTAssertTrue(row.exists(within: 10), "no card for the video in Takes")
        app.scroll(to: row)
        shot(app, "Takes with the video in parts")
        say("the video's card: label '\(row.label)' value '\(row.value as? String ?? "-")'")
        XCTAssertTrue(row.label.contains("Put together"), "VoiceOver doesn't read Put together on a video in parts (M16)")
        row.press(forDuration: 1.2)
        let menu = app.collectionViews.firstMatch
        _ = menu.exists(within: 5)
        let items = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && !$0.label.isEmpty }.map(\.label)
        shot(app, "the video's menu")
        say("the video's menu: \(items.map { "'\($0)'" }.joined(separator: " "))")
        XCTAssertFalse(items.contains("Mark as best"), "Mark as best on a video in parts (M16)")
        let recordLeft = app.buttons["Record what's left"]
        XCTAssertTrue(recordLeft.exists, "no Record what's left on a video with parts missing")
        guard recordLeft.exists else { return }
        recordLeft.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "Record what's left didn't open the camera")
        let there = driver.read("Record what's left")
        describeCamera(app, "Record what's left")
        say("Record what's left: the text at \(there.offset), the parts ended at \(after.offset)")
        XCTAssertGreaterThan(there.offset, 3, "Record what's left opens at the top, not after the parts")
    }

    // MARK: - The length goal

    /// TikTok with Creator Rewards (a minute): a part stopped mid-script never warns (M1); the script's end with the video still short warns
    /// with "Keep recording" (decision G) instead of stopping.
    func testTheLengthGoalAcrossParts() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        let chip = app.buttons["prompter.aspectButton"]
        XCTAssertTrue(chip.waitForHittable(timeout: 10), "no network chip")
        say("network chip: '\(chip.label)' value '\(chip.value as? String ?? "-")'")
        chip.tap()
        let tiktok = app.buttons["destination.tiktok"]
        if tiktok.exists(within: 5) { tiktok.tap() }
        let rewards = app.switches["destination.monetizationToggle"].firstMatch
        if rewards.exists(within: 3), rewards.value as? String == "0" {
            let control = rewards.switches.firstMatch
            if control.exists { control.tap() } else { rewards.tap() }
        }
        shot(app, "TikTok with Creator Rewards")
        say("Creator Rewards: \(rewards.exists ? (rewards.value as? String ?? "?") : "absent")")
        if app.buttons["prompter.keepSetupButton"].exists(within: 2) { app.buttons["prompter.keepSetupButton"].tap() }
        if !app.buttons["prompter.recordButton"].isHittable { closeSheet(app) }
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 10), "no camera after the network")
        // A part stopped mid-script.
        let record = app.buttons["prompter.recordButton"]
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "part 1 didn't start")
        sleep(5)
        describeCamera(app, "part 1 recording")
        record.tap()
        let warning = app.buttons["prompter.keepGoingButton"]
        let warned = warning.exists(within: 3)
        shot(app, "part 1 stopped mid-script")
        say("part 1 stopped mid-script: warning \(warned)")
        XCTAssertFalse(warned, "stopping a part mid-script warns about the video's length (M1)")
        if warned { app.buttons["prompter.stopAnywayButton"].tap() }
        XCTAssertTrue(record.waitForHittable(timeout: 15), "no camera after part 1")
        // The rest, to the script's end: the video is still under a minute.
        let started = Date()
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "part 2 didn't start")
        let review = app.buttons["review.backButton"]
        while Date().timeIntervalSince(started) < 120, !warning.exists, !review.exists, !app.element("pick.sheet").exists { sleep(1) }
        shot(app, "the script's end")
        say("the script's end after \(Int(Date().timeIntervalSince(started))) s: warning \(warning.exists)"
            + " ('\(warning.exists ? warning.label : "-")') · review \(review.exists) · recording \(app.element("prompter.recordingBadge").exists)")
        XCTAssertTrue(warning.exists, "the script's end with the video under a minute doesn't warn (M1)")
        if warning.exists {
            XCTAssertEqual(warning.label, "Keep recording", "decision G: the warning's button says Keep recording")
            app.buttons["prompter.stopAnywayButton"].tap()
        }
        driver.leaveThePick()
        if review.waitForHittable(timeout: 20) { describeReview(app, "the last part's review") }
    }

    // MARK: - New video

    /// A part, then ⤒ › New video: the strip starts again, the text goes to the top, and Takes holds two videos of the script (M11).
    func testNewVideoInTheMiddleOfTheParts() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1", seconds: 4)
        describeCamera(app, "part 1 in")
        driver.newVideo("New video")
        let fresh = driver.read("after New video")
        describeCamera(app, "after New video")
        XCTAssertEqual(fresh.offset, 0, accuracy: 1, "New video didn't take the text to the top")
        driver.recordAPart("the new video's part 1", seconds: 4)
        describeCamera(app, "the new video's part 1")
        openTakes(app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.' AND label CONTAINS '3 morning habits'"))
        _ = rows.firstMatch.exists(within: 10)
        shot(app, "Takes after New video")
        say("Takes after New video: \(rows.allElementsBoundByIndex.map { "'\($0.label)'" }.joined(separator: " "))")
        XCTAssertGreaterThanOrEqual(rows.count, 2, "New video didn't make a video of its own in Takes")
        // One part so far is a video in parts, as the camera says ("Part 1 is in."), never Ready to post (QA 18/12/2026).
        let lone = rows.allElementsBoundByIndex.first { $0.label.contains("1 part ·") }
        XCTAssertNotNil(lone, "the new video's one part doesn't read as a video in parts")
        if let lone {
            XCTAssertTrue(lone.label.contains("Put together") && lone.label.contains("to record"), "the one part reads '\(lone.label)'")
            XCTAssertFalse(lone.label.contains("Ready to post"), "Takes tells the creator to post one part of the video")
        }
    }

    // MARK: - Helpers

    private func openTakes(_ app: XCUIApplication) {
        let close = app.buttons["prompter.closeButton"]
        if !close.isHittable { app.element("prompter.showControlsArea").tap() }
        XCTAssertTrue(close.waitForHittable(timeout: 10), "no way out of the camera")
        close.tap()
        // The camera closes onto the script's page, which hides the tabs: back to Scripts first.
        if app.pageBackButton.waitForHittable(timeout: 5) { app.pageBackButton.tap() }
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 10), "no Takes tab")
        takes.tap()
        sleep(2)
    }

    private func closeSheet(_ app: XCUIApplication) {
        let close = app.buttons.matching(NSPredicate(format: "identifier == 'sheet.closeButton' OR label == 'Close' OR label == 'Done'"))
            .allElementsBoundByIndex.first { $0.isHittable }
        if let close { close.tap() } else { app.swipeDown() }
        sleep(1)
    }

    private func describeCamera(_ app: XCUIApplication, _ step: String) {
        shot(app, step)
        let card = app.element("prompter.continuation")
        let strip = app.element("prompter.partsStrip")
        let title = app.element("prompter.recordingTitle")
        say("\(step): card '\(card.exists ? card.label : "-")' · strip \(strip.exists ? "'\(strip.label)'" : "absent")"
            + " · title '\(title.exists ? title.label : "-")'")
    }

    private func describeReview(_ app: XCUIApplication, _ step: String) {
        shot(app, step)
        let label = app.element("review.takeLabel")
        say("\(step): '\(label.exists ? label.label : "-")' · \(visibleButtons(app))")
    }

    /// The buttons on screen, by their frames (`isHittable` fails on an element whose hit point can't be worked out).
    private func visibleButtons(_ app: XCUIApplication) -> String {
        let screen = app.frame
        return app.buttons.allElementsBoundByIndex
            .filter { !$0.label.isEmpty && !$0.frame.isEmpty && screen.intersects($0.frame) }
            .map { "'\($0.label)'" }.joined(separator: " ")
    }

    private func pickScrollMode(_ app: XCUIApplication, _ mode: String) {
        let button = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons[mode]
        if button.waitForHittable(timeout: 3), !button.isSelected { button.tap() }
        if !button.isSelected { say("\(mode) didn't stay picked") }
    }

    nonisolated private func say(_ text: String) {
        print("PARTS MAP · \(text)")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + " hierarchy"
        tree.lifetime = .keepAlways
        add(tree)
    }
}
