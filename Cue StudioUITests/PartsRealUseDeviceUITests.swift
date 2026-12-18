//
//  PartsRealUseDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Recording in parts as a creator does, on a real camera (in memory: nothing stays on the phone): parts, Redo this part, the part's
/// review, the script's end, Done · Edit video · N parts, Before you edit, the editor and Share (to a fake share sheet); the teleprompter
/// while a take records (the finger, ⤒, Pause and the paused line); Selfie ↔ Studio between parts; Cue sent away mid-part; the first
/// look. With `TEST_RUNNER_CUE_PARTS_QA_VOICE=1` the voice comes from outside: the Mac beside the iPhone (or whoever runs it) reads aloud
/// each line the log gives as `CUE SAY: …`.
/// Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_PARTS_QA=1 scripts/test.sh device-ui PartsRealUseDeviceUITests[/test]` (Ajustes › Desenvolvedor ›
/// Enable UI Automation).
@MainActor
final class PartsRealUseDeviceUITests: XCTestCase {
    private static let lines = [
        "Okay, real talk. Three tiny habits completely changed my mornings, and none of them take more than five minutes.",
        "Number one: I don't touch my phone for the first twenty minutes. No emails, no scrolling. Just water and daylight.",
        "Number two: I write down one thing. Not a to-do list. One thing that would make today a win.",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
        guard ProcessInfo.processInfo.environment["CUE_PARTS_QA"] != nil else {
            throw XCTSkip("Only on a phone whose owner agreed: TEST_RUNNER_CUE_PARTS_QA=1")
        }
        executionTimeAllowance = 600
    }

    // MARK: - Parts, end to end

    /// Part 1 and part 2 stopped mid-script, part 2 redone shorter, its review, the rest to the script's end, Done · Edit video · N parts,
    /// Before you edit, the editor and Share.
    func testPartsEndToEndInSteady() {
        var driver = PrompterDriver.openRecorder(extra: ["-uiTestFakeShareSheet"])
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1", seconds: 5)
        describeCamera(app, "after part 1")
        XCTAssertTrue(app.element("prompter.partsStrip").exists, "no parts strip after part 1")
        driver.recordAPart("part 2", seconds: 6)
        describeCamera(app, "after part 2")
        let redo = app.buttons["prompter.continuation.redo"]
        XCTAssertTrue(redo.waitForHittable(timeout: 10), "no Redo this part")
        redo.tap()
        describeCamera(app, "redo asked")
        driver.recordAPart("part 2 again, shorter", seconds: 3)
        describeCamera(app, "after the redo")
        // The part's review, one tap away.
        let lastTake = app.buttons["prompter.lastTakeButton"]
        if lastTake.waitForHittable(timeout: 5) {
            lastTake.tap()
            XCTAssertTrue(app.buttons["review.backButton"].waitForHittable(timeout: 20), "no review of the part")
            describeReview(app, "a part's review")
            XCTAssertTrue(app.element("review.keptInTakes").exists, "a part's review offers the free exports")
            app.buttons["review.backButton"].tap()
            XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "back from the part's review isn't the camera")
        } else {
            say("no Last take on the camera after the parts")
        }
        // The rest, to the script's end (Steady), opens its review.
        let started = Date()
        app.buttons["prompter.recordButton"].tap()
        let back = app.buttons["review.backButton"]
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        while Date().timeIntervalSince(started) < 180, !back.exists {
            if stopAnyway.exists { stopAnyway.tap() }
            driver.leaveThePick()
            _ = back.waitForExistence(timeout: 2)
        }
        say("the last part ran \(seconds(since: started)) to its review")
        XCTAssertTrue(back.waitForHittable(timeout: 10), "the last part never reached the script's end")
        describeReview(app, "the last part's review")
        back.tap()
        let done = app.buttons["prompter.continuation.done"]
        XCTAssertTrue(done.waitForHittable(timeout: 15), "nothing offers Done · Edit video once every part is in")
        describeCamera(app, "every part in")
        done.tap()
        let sheet = app.element("beforeYouEdit.sheet")
        XCTAssertTrue(sheet.exists(within: 15), "Done didn't open Before you edit")
        shot(app, "before you edit")
        say("before you edit: " + texts(in: sheet))
        let edit = app.buttons["beforeYouEdit.edit"]
        XCTAssertTrue(edit.waitForHittable(timeout: 10))
        let opening = Date()
        edit.tap()
        EditorApp.waitUntilReady(app)
        say("editor ready \(seconds(since: opening)) after Edit video · length \(EditorApp.length(app))")
        shot(app, "the editor on the parts")
        let finish = app.buttons["edit.doneButton"]
        XCTAssertTrue(finish.waitForHittable(timeout: 10))
        finish.tap()
        // Done waits while the editor still works on the video (Cut long pauses after Before you edit): it says so in a toast and stays.
        let toast = app.staticTexts["toast"]
        say("Done answered: '\(toast.exists(within: 1) ? toast.label : "-")' · choices \(app.descendants(matching: .any)["edit.doneSheet"].exists)")
        if !app.descendants(matching: .any)["edit.doneSheet"].exists(within: 2) {
            XCTAssertTrue(toast.isGone(within: 30), "the editor's work never ended")
            finish.tap()
            say("Done again: choices \(app.descendants(matching: .any)["edit.doneSheet"].exists(within: 5))")
        }
        sleep(1)
        shot(app, "after the editor's Done")
        say("after Done: " + visibleButtons(app))
        let share = app.buttons["review.shareButton"]
        guard share.waitForHittable(timeout: 20) else {
            say("no Share after the editor's Done")
            return
        }
        say("Share reads '\(share.label)'")
        share.tap()
        let ready = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'shareFlow.start', 'ready.sheet'}")).firstMatch
        let exporting = Date()
        XCTAssertTrue(ready.exists(within: 300), "Share never got the video ready")
        say("Share: \(ready.identifier) after \(seconds(since: exporting))")
        shot(app, "share")
    }

    /// Redo this part, then the last take's review: on 18/12/2026 that review ran the main thread out of stack and Cue closed
    /// (`ReviewControls`). It opens, says the part stays in Cue, and ‹ goes back to the camera.
    func testThePartsReviewAfterARedo() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1", seconds: 4)
        driver.recordAPart("part 2", seconds: 5)
        let redo = app.buttons["prompter.continuation.redo"]
        XCTAssertTrue(redo.waitForHittable(timeout: 10), "no Redo this part")
        redo.tap()
        driver.recordAPart("part 2 again, shorter", seconds: 2)
        let lastTake = app.buttons["prompter.lastTakeButton"]
        XCTAssertTrue(lastTake.waitForHittable(timeout: 10), "no Last take on the camera")
        lastTake.tap()
        let back = app.buttons["review.backButton"]
        XCTAssertTrue(back.waitForHittable(timeout: 20), "the part's review didn't open (Cue \(app.state == .runningForeground ? "is up" : "closed"))")
        describeReview(app, "the redone part's review")
        XCTAssertTrue(app.element("review.keptInTakes").exists, "the part's review doesn't say it stays in Cue")
        // Each take of the video, by the strip's swipe: every review of a part opens.
        for step in 1...2 {
            app.swipeRight()
            sleep(2)
            XCTAssertEqual(app.state, .runningForeground, "Cue closed on the review of another part")
            describeReview(app, "another part's review \(step)")
        }
        back.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "‹ from the part's review isn't the camera")
    }

    // MARK: - The teleprompter while a take records

    /// Voice Following with a voice: the finger moves the text up and down without stopping it, ⤒ goes back to the top and keeps
    /// listening without ▶, only Pause pauses (the text waits while the voice goes on, and says so), ▶ goes on.
    func testTheTextWhileRecordingInVoice() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Voice")
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "the take didn't start")
        speak(0)
        let heard = driver.read("after the first line")
        say("voice: offset \(heard.offset) playing \(heard.isPlaying)")
        XCTAssertTrue(heard.isPlaying, "Voice Following isn't listening once the take records")
        if hasVoice { XCTAssertGreaterThan(heard.offset, 3, "the text didn't follow the voice") }
        let text = app.element("prompter.text")
        text.swipeUp(velocity: .slow)
        let up = driver.read("finger up")
        say("finger up: \(heard.offset) → \(up.offset), playing \(up.isPlaying)")
        XCTAssertGreaterThan(up.offset, heard.offset + 3, "the finger didn't move the text on")
        text.swipeDown(velocity: .slow)
        let down = driver.read("finger down")
        say("finger down: \(up.offset) → \(down.offset), playing \(down.isPlaying)")
        XCTAssertLessThan(down.offset, up.offset - 3, "the finger didn't move the text back")
        XCTAssertTrue(down.isRecording, "the finger stopped the take")
        XCTAssertTrue(down.isPlaying, "the finger stopped the listening")
        speak(1)
        let after = driver.read("voice after the finger")
        say("voice after the finger: \(down.offset) → \(after.offset)")
        shot(app, "voice after the finger")
        // ⤒ mid-take.
        tapBackToTheTop(app)
        let top = driver.read("⤒")
        say("⤒: offset \(top.offset) playing \(top.isPlaying) recording \(top.isRecording)")
        XCTAssertEqual(top.offset, 0, accuracy: 1, "⤒ didn't go to the top")
        XCTAssertTrue(top.isRecording, "⤒ stopped the take")
        XCTAssertTrue(top.isPlaying, "⤒ stopped the listening: ▶ would be needed")
        speak(0)
        let fromTop = driver.read("voice from the top")
        say("voice from the top without ▶: offset \(fromTop.offset) playing \(fromTop.isPlaying)")
        if hasVoice { XCTAssertGreaterThan(fromTop.offset, 3, "after ⤒ the text no longer follows the voice without ▶") }
        // Only Pause pauses.
        let pause = app.buttons.matching(NSPredicate(format: "label == 'Pause'")).allElementsBoundByIndex.first { $0.isHittable }
        guard let pause else {
            shot(app, "no Pause in reach")
            XCTFail("no Pause in reach while recording")
            return
        }
        pause.tap()
        let paused = driver.read("paused")
        XCTAssertFalse(paused.isPlaying, "Pause didn't pause")
        speak(1)
        let pausedLine = app.element("prompter.textPausedLine")
        let lineShown = pausedLine.exists(within: 5)
        let still = driver.read("speaking while paused")
        say("paused: \(paused.offset) → \(still.offset) while speaking; line \(lineShown ? "'\(pausedLine.label)'" : "absent")")
        shot(app, "speaking while paused")
        XCTAssertEqual(still.offset, paused.offset, accuracy: 1, "the text moved while paused")
        if hasVoice { XCTAssertTrue(lineShown, "no 'Text paused · tap ▶ to go on' while the voice goes on") }
        let play = app.buttons.matching(NSPredicate(format: "label == 'Play' OR label == 'Resume'")).allElementsBoundByIndex.first { $0.isHittable }
        if let play {
            play.tap()
            speak(2)
            let resumed = driver.read("after ▶")
            say("after ▶: \(still.offset) → \(resumed.offset); paused line \(pausedLine.exists ? "still there" : "gone")")
            XCTAssertTrue(resumed.isPlaying, "▶ didn't go on listening")
            if hasVoice { XCTAssertGreaterThan(resumed.offset, still.offset + 3, "▶ didn't go on with the voice") }
        } else {
            XCTFail("no ▶ in reach while paused")
        }
        driver.stopTake("stop")
        shot(app, "after the take")
    }

    // MARK: - Between parts

    /// A part in Selfie, then Studio (the teleprompter for another camera: it reads, it doesn't record) and back: the text stays where the
    /// next part starts, and the card still says so.
    func testSelfieAndStudioBetweenParts() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1 in Selfie", seconds: 5)
        describeCamera(app, "Selfie after part 1")
        let selfieBefore = driver.read("Selfie after part 1")
        let studio = app.segmentedControls["prompter.mode"].buttons["Studio"]
        XCTAssertTrue(studio.waitForHittable(timeout: 10), "no Studio")
        studio.tap()
        sleep(2)
        let inStudio = driver.read("Studio after part 1")
        describeCamera(app, "Studio after part 1")
        say("Studio after part 1: offset \(selfieBefore.offset) → \(inStudio.offset) mode \(inStudio.fields["mode"] ?? "?")")
        let selfie = app.segmentedControls["prompter.mode"].buttons["Selfie"]
        XCTAssertTrue(selfie.waitForHittable(timeout: 10), "no Selfie")
        selfie.tap()
        sleep(2)
        let back = driver.read("Selfie again")
        describeCamera(app, "Selfie again")
        say("Selfie again: offset \(back.offset)")
        XCTAssertEqual(back.offset, selfieBefore.offset, accuracy: 2, "Selfie ↔ Studio lost where the next part starts")
        XCTAssertTrue(app.element("prompter.continuation").exists, "the card is gone after Studio")
        driver.recordAPart("part 2 in Selfie", seconds: 3)
        describeCamera(app, "Selfie after part 2")
    }

    /// Cue sent to the Home Screen mid-part, then back: the take is kept as a part and the next one starts after it.
    func testCueSentAwayMidPart() {
        var driver = PrompterDriver.openRecorder()
        let app = driver.app
        driver.setCountdown("Off")
        pickScrollMode(app, "Steady")
        driver.recordAPart("part 1", seconds: 4)
        let before = driver.read("before part 2")
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "no take")
        sleep(5)
        let midway = driver.read("part 2 midway")
        XCUIDevice.shared.press(.home)
        sleep(6)
        app.activate()
        let review = app.buttons["review.backButton"]
        let camera = app.buttons["prompter.recordButton"]
        XCTAssertTrue(review.exists(within: 15) || camera.exists(within: 5), "Cue didn't come back")
        shot(app, "back from the Home Screen")
        say("away mid-part: \(review.exists ? "the review" : "the camera") on return; part 2 began at \(before.offset), was at \(midway.offset)")
        if review.exists { review.tap() }
        XCTAssertTrue(camera.waitForHittable(timeout: 15))
        let back = driver.read("camera after")
        say("camera after: offset \(back.offset) recording \(back.isRecording)")
        describeCamera(app, "after Cue came back")
        XCTAssertFalse(back.isRecording, "the take records on after Cue came back")
        XCTAssertGreaterThan(back.offset, before.offset + 3, "the next part doesn't start after the interrupted one")
        driver.recordAPart("part 3", seconds: 3)
        describeCamera(app, "after part 3")
    }

    /// The recorder's first look on a phone that never set it: the text size and the guide, with their frames, and a picture.
    func testTheFirstLook() {
        let driver = PrompterDriver.openRecorder(extra: ["-uiTestLayoutProbe"])
        let app = driver.app
        sleep(3)
        let text = app.element("prompter.text")
        let guide = app.element("prompter.readingLineHandle")
        let probe = app.element("prompter.layoutProbe")
        say("first look: screen \(app.frame.size) text \(text.frame.integral) guide \(guide.exists ? "\(guide.frame.integral)" : "absent")"
            + " probe '\(probe.exists ? probe.label : "-")'")
        if guide.exists, text.exists {
            let fraction = (guide.frame.midY - text.frame.minY) / max(text.frame.height, 1)
            say(String(format: "guide at %.0f%% of the text window", fraction * 100))
        }
        shot(app, "first look")
    }

    // MARK: - Helpers

    /// The camera's words for the parts: the card, its buttons, the strip and the title.
    private func describeCamera(_ app: XCUIApplication, _ step: String) {
        shot(app, step)
        let card = app.element("prompter.continuation")
        let strip = app.element("prompter.partsStrip")
        let title = app.element("prompter.recordingTitle")
        let probe = app.element("prompter.probe")
        let offset = probe.exists ? PrompterDriver.parse(probe.label).offset : -1
        let buttons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prompter.continuation.'")).allElementsBoundByIndex
            .map { "\($0.identifier.replacingOccurrences(of: "prompter.continuation.", with: ""))='\($0.label)'" }
        say("\(step): card '\(card.exists ? card.label : "-")' \(buttons.joined(separator: " ")) · strip "
            + "\(strip.exists ? "present" : "absent") · title '\(title.exists ? title.label : "-")' · text at \(offset)")
    }

    private func describeReview(_ app: XCUIApplication, _ step: String) {
        shot(app, step)
        let label = app.element("review.takeLabel")
        say("\(step): '\(label.exists ? label.label : "-")' · \(visibleButtons(app)) · kept in Takes \(app.element("review.keptInTakes").exists)")
    }

    /// The buttons on screen, by their frames: `isHittable` fails the test on an element whose hit point can't be worked out (the editor's).
    private func visibleButtons(_ app: XCUIApplication) -> String {
        let screen = app.frame
        return app.buttons.allElementsBoundByIndex
            .filter { !$0.label.isEmpty && !$0.frame.isEmpty && screen.intersects($0.frame) }
            .map { "'\($0.label)'" }.joined(separator: " ")
    }

    private func texts(in element: XCUIElement) -> String {
        element.descendants(matching: .any).allElementsBoundByIndex.filter { !$0.label.isEmpty }.prefix(30).map { "'\($0.label)'" }
            .joined(separator: " ")
    }

    private func pickScrollMode(_ app: XCUIApplication, _ mode: String) {
        let button = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons[mode]
        if button.waitForHittable(timeout: 3), !button.isSelected { button.tap() }
        if !button.isSelected { say("\(mode) didn't stay picked") }
    }

    /// ⤒ in reach while recording (a tap on the picture brings the bar back first), or its menu's Back to the top.
    private func tapBackToTheTop(_ app: XCUIApplication) {
        let tops = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Back to the top' OR identifier == 'prompter.topMenu'"))
        var top = tops.allElementsBoundByIndex.first { $0.isHittable }
        if top == nil {
            app.element("prompter.showControlsArea").tap()
            sleep(1)
            top = tops.allElementsBoundByIndex.first { $0.isHittable }
        }
        guard let top else {
            shot(app, "no ⤒ while recording")
            XCTFail("no ⤒ in reach while recording")
            return
        }
        top.tap()
        if top.identifier == "prompter.topMenu" {
            let item = app.buttons.matching(NSPredicate(format: "identifier != 'prompter.topMenu' AND label BEGINSWITH 'Back to the top'")).firstMatch
            if item.exists(within: 5) { item.tap() } else { say("⤒'s menu has no Back to the top") }
        }
        sleep(1)
    }

    /// A voice reads the lines aloud (`TEST_RUNNER_CUE_PARTS_QA_VOICE=1`); without one, what needs a voice is only logged.
    private var hasVoice: Bool { ProcessInfo.processInfo.environment["CUE_PARTS_QA_VOICE"] != nil }

    /// One line read aloud by the Mac (the log's `CUE SAY:`), and the time it takes.
    private func speak(_ index: Int) {
        guard hasVoice else {
            sleep(2)
            return
        }
        print("CUE SAY: \(Self.lines[index])")
        sleep(UInt32(4 + Self.lines[index].count / 14))
    }

    private func seconds(since date: Date) -> String {
        String(format: "%.1f s", Date().timeIntervalSince(date))
    }

    nonisolated private func say(_ text: String) {
        print("PARTS QA · \(text)")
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
