//
//  CreatorAbuseDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A creator's real day, abused, on a real iPhone (17/12/2026, after 1.0.2 went to real users): takes stopped mid-sentence and retaken
/// over and over in Voice Following and Steady, the shutter tapped twice, 30 takes in one sitting with two deleted and brought back,
/// Cue left mid-take (Home and the Camera, the phone turned), a three-minute take, many editor tools stacked and an Undo/Redo storm,
/// exports in 4K and 1080p with Cue away mid-export and Share tapped twice, sheets opened and closed fast, and the largest text size
/// with the accessibility audit (VoiceOver's labels, hit regions, clipped text). In memory: the creator's library and Photos are never
/// touched (the share sheet is the test's own, Save to Photos off), and no take's words are printed, only counts and times.
///
/// Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_ABUSE_UI=1 [TEST_RUNNER_CUE_REAL_TAKE=<file in Takes>] scripts/test.sh device-ui
/// CreatorAbuseDeviceUITests[/test]` (Ajustes › Desenvolvedor › Enable UI Automation). On the Simulator (`scripts/test.sh only`), the
/// recorder records the stand-in camera (`-uiTestDemoCamera`). Every finding is printed as `ABUSE · <test> · …`.
@MainActor
final class CreatorAbuseDeviceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["CUE_ABUSE_UI"] != nil else {
            throw XCTSkip("Opt-in: TEST_RUNNER_CUE_ABUSE_UI=1")
        }
        let info = ProcessInfo.processInfo
        say("thermal \(info.thermalState.rawValue) · low power \(info.isLowPowerModeEnabled)")
    }

    // MARK: - Recorder

    /// Twelve takes, each stopped a different way (a full sentence, under a second, the shutter tapped twice, the mode switched just
    /// before), every one retaken from its review: each take's review comes, numbered one after the other.
    func testRetakeStormStoppingMidSentenceInVoiceAndSteady() {
        executionTimeAllowance = 600
        let app = launchRecorder()
        var last = 0
        for round in 1...12 {
            let mode = round.isMultiple(of: 2) ? "Steady" : "Voice"
            pickScrollMode(app, mode)
            let held: TimeInterval
            switch round % 4 {
            case 1: held = 3
            case 2: held = 0.3
            case 3: held = 2
            default: held = 1
            }
            let doubled = round % 4 == 3
            let after = record(app, holding: held, doubleTapToStart: doubled, label: "round \(round) \(mode)")
            guard after != .nothing else {
                shot(app, "retake storm round \(round) no review")
                XCTFail("Round \(round) (\(mode), \(held) s\(doubled ? ", shutter twice" : "")): neither a review nor Pick your best take after the take")
                return
            }
            let number = takesInVideo(app)
            say("round \(round) · \(mode) · held \(held) s\(doubled ? " · shutter twice" : "") · \(after) · \(number.map { "\($0) takes" } ?? "no count")")
            if let number {
                XCTAssertEqual(number, last + 1, "Round \(round): the video's takes went \(last) → \(number), not one more")
                last = number
            }
            retake(app)
        }
        shot(app, "retake storm end")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// 30 short takes in one sitting, then from the last one's review: deleted with Undo, two deleted one after the other and Undo,
    /// and Takes still lists the script's video.
    func testThirtyTakesInOneSittingThenDeletesWithUndo() {
        executionTimeAllowance = 600
        let app = launchRecorder()
        pickScrollMode(app, "Steady")
        let started = Date()
        var numbers: [Int] = []
        for round in 1...30 {
            guard record(app, holding: 1, label: "take \(round)") != .nothing else {
                shot(app, "thirty takes stuck at \(round)")
                XCTFail("Take \(round) of 30: neither a review nor Pick your best take after the take")
                return
            }
            if let number = takesInVideo(app) { numbers.append(number) }
            if round < 30 { retake(app) }
        }
        say("30 takes in \(Int(Date().timeIntervalSince(started))) s · counts \(numbers.first ?? 0)…\(numbers.last ?? 0) · distinct \(Set(numbers).count)")
        XCTAssertEqual(numbers, Array(1...30), "The video's take count didn't go up one take at a time: \(numbers)")
        // Pick your best take comes once, at the video's second take; after Record again the next takes open their review.
        let use = app.buttons["pick.use"]
        if use.exists { use.tap() }
        XCTAssertTrue(app.buttons["review.deleteButton"].exists(within: 10), "No review after 30 takes")
        shot(app, "thirty takes review")

        // Delete, Undo: the take is back.
        let label = app.element("review.takeLabel")
        let before = label.label
        let delete = app.buttons["review.deleteButton"]
        XCTAssertTrue(delete.exists(within: 5))
        delete.tap()
        // The review's toast host and the app's under it both list the Undo: the one in reach is the review's.
        let undos = app.buttons.matching(identifier: "toast.action")
        XCTAssertTrue(undos.firstMatch.exists(within: 3), "Deleting a take showed no Undo")
        let undo = undos.allElementsBoundByIndex.first { $0.isHittable } ?? undos.firstMatch
        undo.tap()
        // The take put back is the one the review shows (17/12: it stayed on the one before, TAKE 29 OF 30).
        XCTAssertTrue(label.matches(NSPredicate(format: "label == %@", before), within: 5), "Undo didn't bring the take back: \(label.label)")
        say("Delete then Undo: \(before) → \(label.label)")

        // Two deleted fast, then Undo: the last one comes back (say what happens to the first).
        delete.tap()
        let afterFirst = label.label
        XCTAssertTrue(delete.waitForHittable(timeout: 5))
        delete.tap()
        let afterSecond = label.label
        if undo.exists(within: 3) { undo.tap() }
        sleep(1)
        say("two deletes: \(before) → \(afterFirst) → \(afterSecond) → after Undo \(label.label)")
        shot(app, "two deletes and undo")

        app.buttons["review.backButton"].tap()
        let close = app.buttons["prompter.closeButton"]
        if close.exists(within: 10) { close.tap() }
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 10))
        takes.tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.'"))
        XCTAssertTrue(rows.firstMatch.exists(within: 10), "Takes lists nothing after 30 takes")
        say("Takes rows: \(rows.count)")
        shot(app, "takes after thirty")
    }

    /// Cue left mid-take (Home, then the Camera app, which wants the camera) with the phone turned on the way: on return the take
    /// is kept (a review, or the take in Takes), and the next take records.
    func testLeavingMidTakeAndTurningThePhoneKeepsTheTakeAndTheNextOneRecords() {
        executionTimeAllowance = 600
        let app = launchRecorder()
        pickScrollMode(app, "Voice")
        let shutter = app.buttons["prompter.recordButton"]
        shutter.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "The take didn't start")
        holdText(app)
        sleep(3)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot(app, "turned mid-take")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        XCUIDevice.shared.press(.home)
        #if !targetEnvironment(simulator)
        XCUIApplication(bundleIdentifier: "com.apple.camera").activate()
        #endif
        sleep(8)
        app.activate()
        sleep(3)
        shot(app, "back after leaving mid-take")
        let review = app.buttons["review.backButton"]
        let badge = app.element("prompter.recordingBadge")
        let state = review.exists ? "review" : badge.exists ? "still recording" : shutter.exists ? "recorder idle" : "elsewhere"
        say("back after leaving mid-take: \(state) · \(review.exists ? app.element("review.takeLabel").label : "")")
        stopTake(app)
        if !review.exists(within: 20) {
            // No review: the take should still be in Takes.
            if app.buttons["prompter.closeButton"].exists(within: 5) { app.buttons["prompter.closeButton"].tap() }
            let takes = app.cueTabs["Takes"]
            XCTAssertTrue(takes.exists(within: 10))
            takes.tap()
            let mine = app.takeRow(titled: "3 morning habits")
            shot(app, "takes after leaving mid-take")
            XCTAssertTrue(mine.exists(within: 10), "The take recorded before leaving Cue is gone")
            say("take kept in Takes: \(mine.exists)")
            return
        }
        // The next take records, and the phone pulled down (Notification Center) mid-take doesn't stop it.
        retake(app)
        shutter.tap()
        XCTAssertTrue(badge.exists(within: 15), "The camera didn't record again after Cue came back")
        holdText(app)
        sleep(2)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.005))
        top.press(forDuration: 0.05, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)))
        sleep(3)
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        bottom.press(forDuration: 0.05, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        sleep(2)
        app.activate()
        say("after Notification Center mid-take: recording \(badge.exists) · review \(review.exists)")
        shot(app, "after notification center mid-take")
        stopTake(app)
        XCTAssertTrue(review.exists(within: 20), "No review for the take after Notification Center")
    }

    /// A take of three minutes in Voice Following (the room may be silent: the text waits), then its review and the editor on it.
    func testAThreeMinuteTakeInVoiceFollowingOpensInTheEditor() {
        executionTimeAllowance = 600
        let app = launchRecorder()
        pickScrollMode(app, "Voice")
        // A long take as a creator sets one up: "Stop when script ends" off in Camera settings, or the take ends with the 20 s script.
        let settings = app.buttons["prompter.cameraSettingsButton"]
        XCTAssertTrue(settings.waitForHittable(timeout: 10), "Camera settings out of reach")
        settings.tap()
        // The sheet's Recording part holds the Take card.
        let recording = app.buttons["Recording"]
        if recording.waitForHittable(timeout: 5) { recording.tap() }
        let stopAtEnd = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Stop when script ends'")).firstMatch
        sleep(1)
        if !stopAtEnd.isHittable { app.scroll(to: stopAtEnd) }
        shot(app, "camera settings")
        XCTAssertTrue(stopAtEnd.exists, "No Stop when script ends in Camera settings")
        if stopAtEnd.value as? String == "1" {
            let control = stopAtEnd.switches.firstMatch
            if control.exists { control.tap() } else { stopAtEnd.tap() }
        }
        XCTAssertEqual(stopAtEnd.value as? String, "0", "Stop when script ends didn't turn off")
        // The settings sheet closes with Done.
        let done = app.buttons["Done"]
        if done.waitForHittable(timeout: 3) { done.tap() } else { closeSheet(app) }
        let shutter = app.buttons["prompter.recordButton"]
        XCTAssertTrue(shutter.waitForHittable(timeout: 10))
        shutter.tap()
        let badge = app.element("prompter.recordingBadge")
        XCTAssertTrue(badge.exists(within: 15), "The take didn't start")
        let started = Date()
        while Date().timeIntervalSince(started) < 180 {
            sleep(15)
            XCTAssertEqual(app.state, .runningForeground, "Cue left the screen mid-take")
            XCTAssertTrue(badge.exists, "The take stopped by itself after \(Int(Date().timeIntervalSince(started))) s")
        }
        shot(app, "three minutes recording")
        let stopping = Date()
        stopTake(app)
        let review = app.buttons["review.backButton"]
        // In the silent room nothing was read: a take that read nothing is no part, so its review opens by itself (QA 18/12/2026). If it
        // doesn't, the test says so and goes on as a creator would, through Last take.
        let reviewCame = review.exists(within: 10)
        XCTAssertTrue(reviewCame, "A three-minute take that read nothing didn't open its review by itself")
        if !reviewCame {
            shot(app, "the camera after Stop")
            let lastTake = app.buttons["prompter.lastTakeButton"]
            if !lastTake.isHittable { app.element("prompter.showControlsArea").tap() }
            XCTAssertTrue(lastTake.waitForHittable(timeout: 20), "Neither the review nor Last take after a three-minute take")
            say("three-minute take: the camera came back with it under Last take '\(lastTake.label)'")
            lastTake.tap()
        }
        XCTAssertTrue(review.exists(within: 60), "No review after a three-minute take")
        say("three-minute take: review \(String(format: "%.1f", Date().timeIntervalSince(stopping))) s after Stop")
        let edit = app.buttons["review.editButton"]
        XCTAssertTrue(edit.exists(within: 10))
        let opening = Date()
        edit.tap()
        EditorApp.waitUntilReady(app)
        let length = EditorApp.length(app)
        say("editor ready \(String(format: "%.1f", Date().timeIntervalSince(opening))) s after Edit · length \(length)")
        #if !targetEnvironment(simulator)
        // The Simulator's demo camera files a 2 s video for any take: only a real camera's take is three minutes in the editor.
        XCTAssertTrue(length.hasPrefix("03:") || length.hasPrefix("02:5"), "The editor's length isn't the take's: \(length)")
        #endif
        shot(app, "three-minute take in the editor")
    }

    // MARK: - Editor

    /// Auto edit, a title, music, a filter, a push in, a blurred area and Clean up stacked on a copy of a real take (the demo edit
    /// without one); then Undo tapped as fast as a thumb goes until it can't, Redo the same: every change goes and comes back, the
    /// length with it, and the editor still plays.
    func testStackedToolsThenAnUndoRedoStorm() {
        executionTimeAllowance = 600
        let take = ProcessInfo.processInfo.environment["CUE_REAL_TAKE"]
        let app = take.map { EditorApp.open(arguments: ["-uiTestRealTake", $0]) } ?? EditorApp.open(demo: true)
        let original = EditorApp.length(app)
        let applied = stackTools(app)
        let stacked = EditorApp.length(app)
        say("stacked \(applied.joined(separator: ", ")) · length \(original) → \(stacked)")
        shot(app, "stacked tools")
        XCTAssertGreaterThanOrEqual(applied.count, 4, "Fewer than four tools went in: \(applied)")

        // The storm: as fast as a thumb, no waiting between taps.
        let undo = app.buttons["edit.undoButton"]
        let redo = app.buttons["edit.redoButton"]
        var undos = 0
        while undo.isEnabled, undos < 80 {
            undo.tap()
            undos += 1
        }
        sleep(2)
        let undone = EditorApp.length(app)
        shot(app, "after the undo storm")
        say("undo storm: \(undos) taps · length \(undone)")
        XCTAssertEqual(undone, original, "Undo all the way didn't come back to the take's length")
        var redos = 0
        while redo.exists, redo.isEnabled, redos < 80 {
            redo.tap()
            redos += 1
        }
        sleep(2)
        let redone = EditorApp.length(app)
        shot(app, "after the redo storm")
        say("redo storm: \(redos) taps · length \(redone)")
        XCTAssertEqual(redone, stacked, "Redo all the way didn't bring the edit back")
        XCTAssertEqual(undos, redos, "As many Redos as Undos")

        // Still answering.
        let play = app.buttons["edit.playButton"]
        XCTAssertTrue(play.waitForHittable(timeout: 10), "The editor stopped answering")
        play.tap()
        sleep(2)
        play.tap()
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: - Export

    /// A two-minute full-size take shared in 4K (Pro), with Share tapped twice and Cue away (Home and the Camera) for 25 s mid-export:
    /// the export goes on or says so, and Ready to travel comes. Nothing is shared or saved to Photos.
    func testFourKExportWithShareTappedTwiceAndCueAwayMidway() throws {
        try exportRound(fourK: true, leaves: true)
    }

    /// The same in 1080p, with ‹ tapped mid-export (Keep exporting) instead of leaving.
    func testTenEightyExportWithBackMidway() throws {
        try exportRound(fourK: false, leaves: false)
    }

    // MARK: - Hands

    /// The tabs, the recorder's sheets and the editor's panels opened and closed as fast as a creator flicks: Cue keeps answering.
    func testSheetsAndTabsOpenedAndClosedFast() {
        executionTimeAllowance = 600
        let app = CueApp.launch(seeded: true, extraArguments: cameraArguments)
        XCTAssertTrue(app.cueTabBar.exists(within: 15))
        let tabs = ["Scripts", "Takes", "Profile", "Settings"]
        for _ in 0..<4 {
            for tab in tabs where app.cueTabs[tab].exists { app.cueTabs[tab].tap() }
        }
        app.cueTabs["Scripts"].tap()
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15), "Scripts didn't come back after the tab flicks")
        // In and out of the recorder three times, closing at once.
        for round in 1...3 {
            record.tap()
            allowSystemAlerts()
            let close = app.buttons["prompter.closeButton"]
            XCTAssertTrue(close.exists(within: 15), "Round \(round): the recorder didn't open")
            close.tap()
            XCTAssertTrue(record.exists(within: 10), "Round \(round): the recorder didn't close")
        }
        record.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 15))
        for round in 1...6 {
            let aa = app.buttons["prompter.displayButton"]
            guard aa.waitForHittable(timeout: 5) else {
                XCTFail("Round \(round): Aa can't be tapped")
                return
            }
            aa.tap()
            let done = app.buttons["display.doneButton"]
            if done.exists(within: 5) { done.tap() } else { say("round \(round): Aa didn't open") }
            let mics = app.buttons["prompter.audioInputButton"]
            if mics.waitForHittable(timeout: 5) {
                mics.tap()
                let close = app.buttons["sheet.closeButton"].firstMatch
                if close.exists(within: 5) { close.tap() } else { say("round \(round): microphones didn't open") }
            }
            let chip = app.buttons["prompter.aspectButton"]
            if chip.waitForHittable(timeout: 5) {
                chip.tap()
                if app.buttons["destination.shorts"].exists(within: 5) {
                    app.swipeDown(velocity: .fast)
                    if app.buttons["destination.shorts"].exists(within: 1) {
                        let close = app.buttons["sheet.closeButton"].firstMatch
                        if close.exists { close.tap() }
                    }
                }
            }
        }
        shot(app, "recorder after the sheet flicks")
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 10), "The recorder stopped answering")
        app.buttons["prompter.closeButton"].tap()
        app.terminate()

        // The editor's panels flicked open and shut.
        let editor = EditorApp.open(demo: true)
        for round in 1...4 {
            for id in ["captions", "text", "audio", "filters"] {
                EditorApp.tapTool(editor, id)
                closePanel(editor)
            }
            // The main bar keeps where it was scrolled: Done and the bar itself say the editor answers.
            XCTAssertTrue(editor.buttons["edit.doneButton"].waitForHittable(timeout: 10), "Round \(round): the editor stopped answering")
            XCTAssertTrue(editor.element("edit.toolbar").exists, "Round \(round): the main tools didn't come back")
        }
        shot(editor, "editor after the panel flicks")
    }

    /// The largest text size through a day (Scripts, the recorder, a take's review, the editor), each screen audited as VoiceOver and
    /// Dynamic Type see it: the issues are counted and kept, and the controls a take needs can still be touched.
    func testTheLargestTextSizeAndTheAccessibilityAuditThroughADay() throws {
        executionTimeAllowance = 600
        let size = "UICTContentSizeCategoryAccessibilityXXXL"
        let app = CueApp.launch(seeded: true, sampleVideo: true, contentSize: size, extraArguments: cameraArguments)
        XCTAssertTrue(app.cueTabBar.exists(within: 15))
        var issues: [String] = []
        audit(app, "scripts", into: &issues)
        let record = app.buttons["row.recordButton"].firstMatch
        if record.exists(within: 10) {
            record.tap()
            allowSystemAlerts()
            let shutter = app.buttons["prompter.recordButton"]
            XCTAssertTrue(shutter.exists(within: 15), "No recorder at the largest size")
            XCTAssertTrue(shutter.isHittable, "Record can't be touched at the largest size")
            sleep(2)
            audit(app, "recorder", into: &issues)
            app.buttons["prompter.closeButton"].tap()
        } else {
            say("no record button on Scripts at the largest size")
        }
        CueApp.openTake(app)
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.exists(within: 10), "No review at the largest size")
        audit(app, "review", into: &issues)
        app.terminate()
        let editor = EditorApp.open(demo: true, arguments: ["-UIPreferredContentSizeCategoryName", size])
        XCTAssertTrue(editor.buttons["edit.doneButton"].waitForHittable(timeout: 10), "Done can't be touched in the editor at the largest size")
        audit(editor, "editor", into: &issues)
        EditorApp.tapTool(editor, "captions")
        audit(editor, "editor captions", into: &issues)
        say("audit: \(issues.count) issues")
        for issue in issues { say("audit issue · \(issue)") }
    }

    /// The owner's hard takes (17/12/2026: a still head, walking, … in three parts, each recorded twice), each edited on an in-memory
    /// COPY (`-uiTestRealTake`): the stacked tools (Auto edit, a title, music, a filter, a push in, a blurred area, Clean up), an
    /// Undo/Redo storm back to the start and forward again. The takes are never changed, and nothing they say is logged: lengths, counts
    /// and times only. `TEST_RUNNER_CUE_ABUSE_TAKES=<file>,<file>` (names in Takes); the ones past six minutes wait for the next run.
    func testTheOwnersHardTakesOnCopies() throws {
        guard let list = ProcessInfo.processInfo.environment["CUE_ABUSE_TAKES"] else {
            throw XCTSkip("Set TEST_RUNNER_CUE_ABUSE_TAKES to take file names in Takes")
        }
        executionTimeAllowance = 600
        let started = Date()
        for name in list.split(separator: ",").map(String.init) {
            guard Date().timeIntervalSince(started) < 360 else {
                say("\(name): left for the next run")
                continue
            }
            let opening = Date()
            let app = EditorApp.open(arguments: ["-uiTestRealTake", name])
            let full = EditorApp.length(app)
            say("\(name) · editor ready in \(seconds(since: opening)) · length \(full)")
            let stacking = Date()
            let applied = stackTools(app)
            let stacked = EditorApp.length(app)
            say("\(name) · \(applied.joined(separator: ", ")) in \(seconds(since: stacking)) · length \(full) → \(stacked)")
            shot(app, "\(name) stacked")
            let undo = app.buttons["edit.undoButton"]
            var undos = 0
            while undo.isEnabled, undos < 40 {
                undo.tap()
                undos += 1
            }
            let undone = EditorApp.length(app)
            let redo = app.buttons["edit.redoButton"]
            var redos = 0
            while redo.isEnabled, redos < 40 {
                redo.tap()
                redos += 1
            }
            let redone = EditorApp.length(app)
            say("\(name) · \(undos) Undo → \(undone) · \(redos) Redo → \(redone)")
            XCTAssertEqual(undone, full, "\(name): Undo all the way didn't give the take's length back")
            XCTAssertEqual(redone, stacked, "\(name): Redo all the way didn't give the edit back")
            app.terminate()
        }
    }

    // MARK: - Helpers

    private func seconds(since date: Date) -> String {
        String(format: "%.1f s", Date().timeIntervalSince(date))
    }

    /// The recorder needs no hardware on the Simulator.
    private var cameraArguments: [String] {
        #if targetEnvironment(simulator)
        ["-uiTestDemoCamera"]
        #else
        []
        #endif
    }

    private func launchRecorder() -> XCUIApplication {
        let app = CueApp.launch(seeded: true, extraArguments: cameraArguments)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        allowSystemAlerts()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 15), "The recorder didn't open")
        // The camera running (its message gone).
        sleep(3)
        return app
    }

    /// Voice or Steady, when the switch is in reach.
    private func pickScrollMode(_ app: XCUIApplication, _ mode: String) {
        let button = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons[mode]
        if button.waitForHittable(timeout: 3), !button.isSelected { button.tap() }
        if !button.isSelected { say("\(mode) didn't stay picked") }
    }

    /// Holds the text still (Pause) once a take records: "Stop when script ends" (on by default) would end a take held longer than the
    /// sample script's 20 s, and a Stop tapped then races the end.
    private func holdText(_ app: XCUIApplication) {
        // The recording row's ‖ (labelled Pause), else the full bar's play button once a tap on the screen brings it back.
        var play = app.buttons.matching(NSPredicate(format: "label == 'Pause'")).firstMatch
        if !play.waitForHittable(timeout: 3) {
            let area = app.element("prompter.showControlsArea")
            if area.exists(within: 2) { area.tap() }
            play = app.buttons["prompter.playButton"]
        }
        guard play.waitForHittable(timeout: 5) else {
            say("Pause out of reach mid-take")
            return
        }
        play.waitUntilStill()
        if play.label == "Pause" { play.tap() }
        say("text held: the button says \(play.label)")
    }

    /// Stop on a take that records, and "Stop anyway" when the network asks.
    private func stopTake(_ app: XCUIApplication) {
        let shutter = app.buttons["prompter.recordButton"]
        if app.element("prompter.recordingBadge").exists, shutter.waitForHittable(timeout: 5) { shutter.tap() }
        let anyway = app.buttons["prompter.stopAnywayButton"]
        if anyway.waitForHittable(timeout: 2) { anyway.tap() }
    }

    /// What a take's Stop opens: its review (the video's first take), "Pick your best take" (two or more and no ★), or nothing.
    private enum After: String {
        case review, pick, nothing
    }

    /// One take: Record (twice in a row when asked), held for the seconds asked once it records, then Stop (and "Stop anyway" when
    /// the script's network asks).
    private func record(_ app: XCUIApplication, holding: TimeInterval, doubleTapToStart: Bool = false, label: String) -> After {
        let shutter = app.buttons["prompter.recordButton"]
        guard shutter.waitForHittable(timeout: 15) else {
            say("\(label): Record can't be touched")
            return .nothing
        }
        let badge = app.element("prompter.recordingBadge")
        if doubleTapToStart {
            shutter.doubleTap()
            // Twice during the countdown may stop it: say what it did, then record if nothing does.
            if !badge.exists(within: 6) {
                say("\(label): the shutter tapped twice left the recorder idle")
                shutter.tap()
            } else {
                say("\(label): the shutter tapped twice started a take")
            }
        } else {
            shutter.tap()
        }
        guard badge.exists(within: 15) else {
            say("\(label): the take didn't start")
            return .nothing
        }
        Thread.sleep(forTimeInterval: holding)
        shutter.tap()
        let anyway = app.buttons["prompter.stopAnywayButton"]
        if anyway.waitForHittable(timeout: 2) { anyway.tap() }
        let review = app.buttons["review.backButton"]
        let pick = app.element("pick.sheet")
        guard waitUntil(25, { review.exists || pick.exists }) else { return .nothing }
        // The pick screen comes over the review: it decides.
        Thread.sleep(forTimeInterval: 0.5)
        return pick.exists ? .pick : .review
    }

    /// Record again (Pick your best take) or Retake (a review): back to the recorder.
    private func retake(_ app: XCUIApplication) {
        let again = app.buttons["pick.recordAgain"]
        let retake = app.buttons["review.retakeButton"]
        if again.exists {
            again.tap()
        } else if retake.exists(within: 5) {
            retake.tap()
        } else {
            app.buttons["review.backButton"].tap()
        }
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "Record again / Retake didn't bring the recorder back")
    }

    /// How many takes the video has: "To pick · 3 takes" on Pick your best take, "Take 3 of 3" (or "Take 1") on a review.
    private func takesInVideo(_ app: XCUIApplication) -> Int? {
        if app.element("pick.sheet").exists {
            // The title's subtitle, "TO PICK · 3 TAKES" (BestTakeProposal.subtitle); the reasons may say "takes" too.
            let subtitle = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^.+ · [0-9]+ TAKES$")).firstMatch
            guard subtitle.exists, let match = subtitle.label.firstMatch(of: /(\d+)/) else { return nil }
            return Int(match.1)
        }
        let numbers = app.element("review.takeLabel").label.matches(of: /(\d+)/).compactMap { Int($0.1) }
        return numbers.last
    }

    /// One export round from the long take's review: Export options set first (the quality; captions off, so nothing waits on speech),
    /// Share tapped twice, then Cue away (Home and the Camera) or ‹ mid-export (Keep exporting); the export has to reach the networks
    /// (Ready to travel), where the test stops: nothing is shared and Save to Photos is never started.
    private func exportRound(fourK: Bool, leaves: Bool) throws {
        executionTimeAllowance = 600
        var arguments = ["-uiTestLongTake", "120", "-uiTestFakeShareSheet"]
        if fourK { arguments.append("-uiTestFourKTakes") }
        let app = CueApp.launch(seeded: true, pro: true, sampleVideo: true, extraArguments: arguments)
        let quality = fourK ? "4K" : "1080p"
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 120), "The long take wasn't written in time")
        takes.tap()
        let row = app.takeRow()
        XCTAssertTrue(row.exists(within: 10))
        row.tap()
        let options = app.buttons["review.exportOptions"]
        XCTAssertTrue(options.waitForHittable(timeout: 10), "No Export options on the review")
        options.tap()
        let picker = app.segmentedControls["share.quality"]
        if picker.exists(within: 5) {
            picker.buttons[quality].tap()
            XCTAssertTrue(picker.buttons[quality].isSelected, "\(quality) didn't stay picked")
        } else {
            XCTAssertFalse(fourK, "No quality choice for a 4K take")
        }
        let captions = app.switches["share.captionsToggle"]
        if captions.exists, captions.value as? String == "1" {
            let control = captions.switches.firstMatch
            if control.exists { control.tap() } else { captions.tap() }
        }
        closeSheet(app)
        XCTAssertTrue(options.waitForHittable(timeout: 5), "Export options didn't close")
        say("export options: \(options.label)")
        let share = app.buttons["review.shareButton"]
        XCTAssertTrue(share.waitForHittable(timeout: 10))
        let started = Date()
        share.doubleTap()
        let progress = app.descendants(matching: .any)["review.export.progress"]
        XCTAssertTrue(progress.exists(within: 15), "Share tapped twice started no export")
        sleep(4)
        if leaves {
            XCUIDevice.shared.press(.home)
            #if !targetEnvironment(simulator)
            XCUIApplication(bundleIdentifier: "com.apple.camera").activate()
            #endif
            sleep(25)
            app.activate()
            sleep(2)
            let toast = app.descendants(matching: .any).matching(identifier: "toast").firstMatch
            let stopped = app.descendants(matching: .any)["review.exportStopped"]
            say("\(quality) back after 25 s away: exporting \(progress.exists ? progress.label : "no") · stopped notice \(stopped.exists) · toast \(toast.exists ? toast.label : "none")")
            shot(app, "\(quality) back mid-export")
        } else {
            let back = app.buttons["review.backButton"]
            if back.waitForHittable(timeout: 3) {
                back.tap()
                let keep = app.alerts.buttons["Keep exporting"]
                if keep.exists(within: 5) { keep.tap() } else { say("‹ mid-export didn't ask") }
            } else {
                say("‹ out of reach mid-export")
            }
        }
        let start = app.buttons["shareFlow.start"]
        let ready = app.descendants(matching: .any)["ready.sheet"]
        let resume = app.buttons["review.exportStopped.save"]
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline, !start.exists, !ready.exists {
            if app.buttons["review.exportFailed.retry"].exists {
                shot(app, "export failed")
                XCTFail("The export failed (\(quality), \(leaves ? "Cue away" : "‹ mid-export"))")
                return
            }
            if resume.exists {
                say("\(quality): the export stopped while Cue was away and offers to save it again")
                shot(app, "\(quality) export stopped")
                return
            }
            usleep(500_000)
        }
        let seconds = Int(Date().timeIntervalSince(started))
        let done = start.exists || ready.exists
        say("\(quality) export of a 120 s take, \(leaves ? "Cue away 25 s" : "‹ mid-export"): \(done ? "ready" : "not ready") in \(seconds) s")
        shot(app, "\(quality) after export")
        XCTAssertTrue(done, "The export never reached Ready to travel in 7 minutes")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "ready.sheet").count, 1, "Share tapped twice made two Ready sheets")
    }

    /// Auto edit, a title, music, a filter, a push in, a blurred area and Clean up, each when its tool is there: what went in.
    private func stackTools(_ app: XCUIApplication) -> [String] {
        var applied: [String] = []

        // Auto edit: captions heard, pauses out, zoom.
        if tool(app, "autoEdit") {
            let run = app.buttons["edit.autoEdit.run"]
            if run.exists(within: 5) {
                run.tap()
                let result = app.descendants(matching: .any)["edit.autoEdit.result.speech"]
                if result.exists(within: 240) { applied.append("autoEdit") } else { say("Auto edit didn't finish in 4 min") }
            }
            closeSheet(app)
        }
        if tool(app, "text"), tool(app, "title") {
            applied.append("title")
            closePanel(app)
        }
        if tool(app, "audio"), tool(app, "music") {
            let add = app.buttons["edit.library.add.morningNotes"]
            if add.waitForHittable(timeout: 10) {
                add.tap()
                if add.isGone(within: 60) {
                    applied.append("music")
                } else {
                    say("music: + on Morning Notes left the sheet open for 60 s (spinner \(app.activityIndicators.firstMatch.exists))")
                    shot(app, "music add stayed")
                    closeSheet(app)
                }
            }
            closePanel(app)
        }
        if tool(app, "filters") {
            let natural = app.buttons["edit.filter.natural"]
            if natural.exists(within: 5) {
                natural.tap()
                applied.append("filter")
            }
            closePanel(app)
        }
        if tool(app, "edit"), tool(app, "zoom") {
            let push = app.buttons["edit.zoom.pushIn"]
            if push.exists(within: 5) {
                push.tap()
                applied.append("zoom")
            }
            closePanel(app)
        }
        if tool(app, "blurArea") {
            let draw = app.buttons["edit.blur.draw"]
            if draw.exists(within: 10) {
                draw.tap()
                applied.append("blur")
            }
            closePanel(app)
        }
        if tool(app, "pauses") {
            let apply = app.buttons["edit.pauses.apply"]
            if apply.exists(within: 60), apply.isEnabled {
                apply.tap()
                applied.append("cleanUp")
            }
            closePanel(app)
        }
        return applied
    }

    /// A toolbar tool, when it's there (some only show at a clip, some only on some takes).
    private func tool(_ app: XCUIApplication, _ id: String) -> Bool {
        let button = app.buttons["edit.toolbar.\(id)"]
        guard button.exists(within: 3) else {
            say("no tool \(id)")
            return false
        }
        EditorApp.tapTool(app, id)
        return true
    }

    /// ✓ on whatever panel is open, then back to the main tools.
    private func closePanel(_ app: XCUIApplication) {
        let apply = app.buttons["edit.panel.apply"]
        if apply.exists(within: 2) { apply.tap() }
        for _ in 0..<2 {
            let back = app.buttons["edit.toolbar.back"]
            if back.exists(within: 1) { back.tap() }
        }
    }

    /// The glass ✕ of a sheet (Auto edit).
    private func closeSheet(_ app: XCUIApplication) {
        let close = app.buttons.matching(NSPredicate(format: "label == 'Close' OR identifier == 'Close' OR identifier == 'sheet.closeButton'")).firstMatch
        if close.exists(within: 3) { close.tap() }
    }

    /// The screen's accessibility audit, its issues kept (none fails the test by itself: the report ranks them).
    private func audit(_ app: XCUIApplication, _ screen: String, into issues: inout [String]) {
        shot(app, "largest text · \(screen)")
        var found: [String] = []
        do {
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped, .dynamicType]) { issue in
                let element = issue.element.map { "type \($0.elementType.rawValue) '\($0.identifier)' '\($0.label.prefix(40))' at \($0.frame.integral)" } ?? "?"
                found.append("\(screen) · \(issue.auditType.rawValue) · \(element) · \(issue.compactDescription)")
                return true
            }
        } catch {
            found.append("\(screen) · audit failed: \(error.localizedDescription)")
        }
        issues += found
    }

    nonisolated private func say(_ text: String) {
        print("ABUSE · \(name) · \(text)")
    }

    /// The picture and the hierarchy, kept in the result bundle.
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
