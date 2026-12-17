//
//  PrompterSoakDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The teleprompter worn in on a real iPhone (17/12/2026, after the 1.0.3 preview froze on the countdown's "1"): the recorder opened and
/// closed 50 times, short takes in parts in Selfie (Steady and Voice), practice plays in Studio (which doesn't record), each step answered within two seconds
/// (`PrompterDriver`), and what only a phone has: a part that runs into the script's end in Steady, an interruption mid-part (Siri takes
/// the microphone and the screen), and a video of 4 parts in 4K exported while Cue is away. Pictures of the control sheet before and after
/// the countdown. In memory: nothing stays in the iPhone's library. Each test stays well under the plan's 300 s.
///
/// Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_PROMPTER_SOAK=1 scripts/test.sh device-ui PrompterSoakDeviceUITests[/test]` (Ajustes ›
/// Desenvolvedor › Enable UI Automation). Before and after, the script's caller compares the phone's crash logs (`xcrun devicectl device
/// info files --domain-type systemCrashLogs`): a new "Cue Studio.cpu_resource" or hang is a failure too.
@MainActor
final class PrompterSoakDeviceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["CUE_PROMPTER_SOAK"] != nil else {
            throw XCTSkip("Only on a phone whose owner agreed: TEST_RUNNER_CUE_PROMPTER_SOAK=1")
        }
    }

    // MARK: - Opening and closing

    func testOpenAndCloseInSelfie25Times() {
        openAndClose(times: 25, studio: false)
    }

    func testOpenAndCloseInStudio25Times() {
        openAndClose(times: 25, studio: true)
    }

    // MARK: - Parts

    func testFivePartsInSelfieSteady() {
        var driver = PrompterDriver.openRecorder()
        recordParts(&driver, mode: "Selfie Steady", count: 5, pictures: true)
        // Retake from the last part's review, then one more part: the camera comes back answering.
        driver.retake("Selfie Steady retake")
        driver.recordAPart("Selfie Steady after the retake", seconds: 3)
        print(driver.report())
    }

    /// Voice Following with nobody reading: the text waits for the voice, the screen answers, and nothing loops.
    func testFivePartsInSelfieVoice() {
        var driver = PrompterDriver.openRecorder(extra: ["-uiTestVoiceFollowing", "listening"])
        recordParts(&driver, mode: "Selfie Voice", count: 5, moves: false)
    }

    /// Studio doesn't record: five practice plays and pauses from where the last one stopped, in Steady, then Voice with nobody reading.
    func testFivePracticePlaysInStudio() {
        var driver = PrompterDriver.openRecorder()
        driver.switchMode(to: "Studio", "to Studio")
        for play in 1...5 {
            driver.playAndPause("Studio Steady play \(play)")
        }
        driver.app.terminate()
        var voice = PrompterDriver.openRecorder(extra: ["-uiTestVoiceFollowing", "listening"])
        voice.switchMode(to: "Studio", "to Studio in Voice")
        for play in 1...5 {
            voice.app.buttons["prompter.playButton"].tap()
            // Nobody reads: the text waits for the voice, the screen answers and nothing loops.
            let first = voice.read("Studio Voice play \(play) · waits 1")
            Thread.sleep(forTimeInterval: PrompterDriver.stillTime)
            let second = voice.read("Studio Voice play \(play) · waits 2")
            XCTAssertEqual(first.offset, second.offset, accuracy: 0.6, "Studio Voice play \(play): the text moved with nobody reading")
            XCTAssertLessThanOrEqual(second.layout - first.layout, PrompterDriver.quietLayoutReports, "Studio Voice play \(play): the layout loops")
            voice.app.buttons["prompter.playButton"].tap()
            voice.expectStill("Studio Voice pause \(play)")
        }
        print("PROMPTER SOAK · Studio:\n\(driver.report())\n\(voice.report())")
    }

    // MARK: - What only a phone has

    /// Steady runs into the script's end mid-part: the text stops there, the take goes on, Stop and the review answer, and the next part
    /// starts somewhere the creator can read.
    func testSteadyRunsIntoTheEndOfThePart() {
        var driver = PrompterDriver.openRecorder()
        driver.setCountdown("Off")
        let text = driver.app.element("prompter.text")
        for _ in 0..<6 { text.swipeUp() }
        driver.expectStill("near the end")
        driver.app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(driver.app.element("prompter.recordingBadge").exists(within: 15), "no take")
        let review = driver.app.buttons["review.backButton"]
        var reading = driver.read("recording near the end")
        let deadline = Date().addingTimeInterval(90)
        while reading.end > 0, reading.offset < reading.end - 1, Date() < deadline {
            Thread.sleep(forTimeInterval: 2)
            if review.exists || driver.app.element("pick.sheet").exists { break }
            reading = driver.read("running to the end")
        }
        print("PROMPTER SOAK · end: offset \(reading.offset) of \(reading.end), playing \(reading.isPlaying), recording \(reading.isRecording)")
        if !review.exists, !driver.app.element("pick.sheet").exists {
            XCTAssertGreaterThanOrEqual(reading.offset, reading.end - 1, "the text never reached its end")
            // At the end, the text rests and the screen still answers (or the take ends by itself into its review).
            let first = driver.read("at the end 1")
            attach(driver.app, "soak end of the script")
            Thread.sleep(forTimeInterval: PrompterDriver.stillTime)
            if !review.exists, !driver.app.element("pick.sheet").exists {
                let second = driver.read("at the end 2")
                XCTAssertEqual(first.offset, second.offset, accuracy: 0.6, "the text moved past its end")
                XCTAssertLessThanOrEqual(second.layout - first.layout, PrompterDriver.quietLayoutReports, "the layout loops at the end")
                if second.isRecording { driver.stopTake("stop at the end") }
            }
        }
        driver.leaveThePick()
        print("PROMPTER SOAK · the take at the end \(review.exists ? "is in its review" : "didn't reach its review")")
        XCTAssertTrue(review.waitForHittable(timeout: 20), "no review after the part that ran out")
        driver.backFromReview("after the end")
        driver.recordAPart("a part after the end", seconds: 3)
        print(driver.report())
    }

    /// Siri takes the microphone and the screen mid-part, as a call does: the take ends or goes on, never freezes, and the next part records.
    func testAnInterruptionMidPart() throws {
        var driver = PrompterDriver.openRecorder()
        driver.setCountdown("Off")
        driver.recordAPart("part before", seconds: 2)
        driver.backFromReview("after the part before")
        driver.app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(driver.app.element("prompter.recordingBadge").exists(within: 15), "no take")
        driver.expectMoving("recording before the interruption")
        XCUIDevice.shared.siriService.activate(voiceRecognitionText: "What time is it")
        sleep(6)
        XCUIDevice.shared.press(.home)
        sleep(1)
        driver.app.activate()
        let review = driver.app.buttons["review.backButton"]
        let camera = driver.app.buttons["prompter.recordButton"]
        XCTAssertTrue(review.exists(within: 15) || camera.exists(within: 5), "Cue didn't come back after the interruption")
        attach(driver.app, "soak after the interruption")
        if review.exists {
            print("PROMPTER SOAK · interruption: the take ended in its review")
            driver.backFromReview("after the interruption")
        } else {
            let reading = driver.read("camera after the interruption")
            print("PROMPTER SOAK · interruption: back on the camera, recording \(reading.isRecording)")
            if reading.isRecording {
                driver.stopTake("stop the interrupted take")
                driver.backFromReview("after the interrupted take")
            } else {
                driver.expectStill("camera after the interruption")
            }
        }
        driver.recordAPart("part after the interruption", seconds: 2)
        print(driver.report())
    }

    /// Four parts recorded in 4K, put together in the editor and shared while Cue is away for 40 s: the video is ready on return.
    func testFourPartsIn4KExportedWithCueAway() {
        // Four parts, the editor, 40 s away and the export: more than the plan's 300 s.
        executionTimeAllowance = 600
        // The Oat script: the long one's seeded takes include a whole one, so its takes would each start a video of their own.
        var driver = PrompterDriver.openRecorder(script: "Oat & Co. · sponsored read", extra: ["-uiTestPro"])
        let app = driver.app
        let settings = app.buttons["prompter.cameraSettingsButton"]
        XCTAssertTrue(settings.waitForHittable(timeout: 10), "no camera settings")
        settings.tap()
        let fourK = app.buttons["4K"].firstMatch
        XCTAssertTrue(fourK.exists(within: 5), "no 4K in the camera settings")
        fourK.tap()
        app.buttons["camera.doneButton"].tap()
        driver.setCountdown("Off")
        for part in 1...4 {
            driver.recordAPart("4K part \(part)", seconds: 4)
            if part < 4 { driver.backFromReview("after 4K part \(part)") }
        }
        let edit = app.buttons["review.editVideoButton"]
        XCTAssertTrue(edit.waitForHittable(timeout: 10), "no Edit video · 4 parts")
        print("PROMPTER SOAK · 4K: \(edit.label)")
        edit.tap()
        // The first time, Before you edit lists the parts: its Edit video.
        if app.element("beforeYouEdit.sheet").exists(within: 10) {
            let go = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit video'")).allElementsBoundByIndex.last { $0.isHittable }
            go?.tap()
        }
        let done = app.buttons["edit.doneButton"]
        XCTAssertTrue(done.waitForHittable(timeout: 60), "the editor didn't open the parts")
        // Done waits while the editor is still cutting long pauses: touch it again until Share is there.
        let share = app.buttons["edit.done.share"]
        let doneBy = Date().addingTimeInterval(60)
        while !share.waitForHittable(timeout: 5), Date() < doneBy {
            if done.isHittable { done.tap() }
        }
        XCTAssertTrue(share.isHittable, "no Share in Done")
        let started = Date()
        share.tap()
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(40)
        app.activate()
        let ready = app.descendants(matching: .any)["ready.sheet"]
        let finished = ready.exists(within: 180)
        let toast = app.descendants(matching: .any).matching(identifier: "toast").firstMatch
        print("PROMPTER SOAK · 4K export: ready \(finished) after \(Int(Date().timeIntervalSince(started))) s"
            + (finished ? "" : " · toast: \(toast.exists ? toast.label : "none")"))
        attach(app, "soak 4K export on return")
        XCTAssertTrue(finished, "the 4K video in parts wasn't ready")
    }

    // MARK: - Helpers

    private func openAndClose(times: Int, studio: Bool) {
        var driver = PrompterDriver.openRecorder()
        if studio { driver.switchMode(to: "Studio", "to Studio") }
        let started = Date()
        for round in 1...times {
            driver.expectStill("round \(round) · open")
            let close = driver.app.buttons["prompter.closeButton"]
            XCTAssertTrue(close.waitForHittable(timeout: 10), "round \(round): no ✕")
            close.tap()
            let record = driver.app.buttons["detail.recordButton"]
            XCTAssertTrue(record.waitForHittable(timeout: 10), "round \(round): the script page didn't come back")
            record.tap()
            XCTAssertTrue(driver.app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "round \(round): the recorder didn't open")
        }
        print("PROMPTER SOAK · opened and closed \(times)× in \(studio ? "Studio" : "Selfie") in \(Int(Date().timeIntervalSince(started))) s")
        print(driver.report())
    }

    private func recordParts(_ driver: inout PrompterDriver, mode: String, count: Int, moves: Bool = true, pictures: Bool = false) {
        if pictures {
            let app = driver.app
            driver.takesPicture = { [weak self] name in self?.attach(app, "soak \(name)") }
        }
        for part in 1...count {
            if pictures, part <= 2 { attach(driver.app, "soak \(mode) part \(part) before the countdown") }
            driver.recordAPart("\(mode) part \(part)", seconds: 3, moves: moves)
            if pictures, part <= 2 { attach(driver.app, "soak \(mode) part \(part) review") }
            if part < count { driver.backFromReview("\(mode) after part \(part)") }
        }
        print("PROMPTER SOAK · \(mode):\n\(driver.report())")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
