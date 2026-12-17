//
//  PrompterResponsivenessUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The teleprompter must never freeze (17/12/2026: the 1.0.3 preview froze on the countdown's "1" when a take went on from where the last
/// one stopped, and opening a script to practise froze too). Each test walks a creator's session through `PrompterDriver`, which checks after
/// every step that a tap is answered within two seconds, that the text moves while it plays and stands still otherwise, and that its layout
/// goes quiet (no loop). The cases cover Selfie and Studio, Steady and Voice, recording and practice, the countdown on and off, the text at the
/// top, placed inside the script and at the end, the smallest and largest text, the first-use look, the largest Dynamic Type, Back to the top,
/// New video, Retake, the review and back, the Home Screen and back, and the microphone refused. The real camera, real speech and a call's
/// interruption only exist on an iPhone (`PrompterSoakDeviceUITests`).
@MainActor
final class PrompterResponsivenessUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The owner's freeze: a take in parts, Steady, the 3 s countdown and the real animations. The second part starts where the first
    /// stopped, through the countdown; Retake; Back to the top.
    func testPartsThroughTheCountdownWithRealAnimations() {
        // The Oat script: the long one's seeded takes include a whole one, so its next take starts a video from the top.
        var driver = PrompterDriver.openRecorder(script: "Oat & Co. · sponsored read", animations: true)
        driver.expectStill("opened")
        driver.recordAPart("part 1")
        driver.backFromReview("after part 1")
        XCTAssertNotEqual(driver.read("placed").placed, "-", "the text should wait where part 1 stopped")
        driver.recordAPart("part 2 from the middle")
        driver.retake("retake part 2")
        driver.recordAPart("part 2 again")
        driver.backFromReview("after part 2 again")
        driver.backToTheTop("back to the top")
        print(driver.report())
    }

    /// First-use look at the largest Dynamic Type, no countdown: parts, a practice play in Selfie, New video.
    func testFirstUseLookAtTheLargestTextWithoutCountdown() {
        // The Oat script: at the largest text the long one's row on Scripts doesn't open its page to a tap.
        var driver = PrompterDriver.openRecorder(
            script: "Oat & Co. · sponsored read", look: "firstUse", contentSize: "UICTContentSizeCategoryAccessibilityXXXL"
        )
        driver.setCountdown("Off")
        driver.expectStill("opened")
        driver.recordAPart("part 1")
        driver.backFromReview("after part 1")
        driver.recordAPart("part 2 from the middle")
        driver.backFromReview("after part 2")
        driver.playAndPause("practice from the middle")
        driver.newVideo("new video")
        driver.recordAPart("new video's part 1")
        print(driver.report())
    }

    /// The text's sliders at their smallest, then at their largest: a part, back, a part from the middle through the countdown.
    func testSmallestAndLargestText() {
        for look in ["smallest", "largest"] {
            var driver = PrompterDriver.openRecorder(look: look)
            driver.expectStill("\(look) · opened")
            driver.recordAPart("\(look) · part 1", seconds: 3)
            driver.backFromReview("\(look) · after part 1")
            driver.recordAPart("\(look) · part 2", seconds: 3)
            driver.backFromReview("\(look) · after part 2")
            print(driver.report())
            driver.app.terminate()
        }
    }

    /// Studio from a text placed inside the script, then back to Selfie: each mode keeps its place, plays, pauses and answers.
    func testStudioPracticeAroundAPlacedText() {
        var driver = PrompterDriver.openRecorder()
        driver.setCountdown("Off")
        driver.recordAPart("part 1", seconds: 3)
        driver.backFromReview("after part 1")
        let placed = driver.read("placed in Selfie")
        driver.switchMode(to: "Studio", "to Studio")
        driver.playAndPause("Studio play")
        driver.app.buttons["prompter.forwardButton"].tap()
        driver.expectStill("Studio forward")
        driver.app.buttons["prompter.backButton"].tap()
        driver.expectStill("Studio back")
        driver.switchMode(to: "Selfie", "back to Selfie")
        let back = driver.read("Selfie again")
        XCTAssertEqual(back.placed, placed.placed, "Selfie lost where the next take starts")
        driver.recordAPart("part 2 after Studio", seconds: 3)
        print(driver.report())
    }

    /// Voice Following (scripted, nobody speaking) from a text moved into the script, through the countdown: the text waits for the voice and
    /// the screen answers; then Steady.
    func testVoiceFollowingFromTheMiddle() {
        var driver = PrompterDriver.openRecorder(extra: ["-uiTestVoiceFollowing", "listening"])
        driver.expectStill("opened in Voice")
        driver.recordAPart("voice part 1", seconds: 2, moves: false)
        driver.backFromReview("after voice part 1")
        // Nobody spoke: the text stayed at the top, so the creator drags it into the script and records from there.
        driver.app.element("prompter.text").swipeUp()
        driver.expectStill("dragged")
        driver.recordAPart("voice part 2 from the middle", seconds: 2, moves: false)
        driver.backFromReview("after voice part 2")
        driver.bringReadingControlsOut()
        let steady = driver.app.buttons.matching(NSPredicate(format: "label == 'Steady'")).firstMatch
        XCTAssertTrue(steady.waitForHittable(timeout: 10), "no Steady")
        steady.tap()
        driver.expectStill("to Steady")
        driver.recordAPart("steady part from the middle", seconds: 2)
        print(driver.report())
    }

    /// The Home Screen while the text waits in the middle, while the countdown runs and while a take records; the microphone refused.
    func testTheHomeScreenAndARefusedMicrophone() {
        var driver = PrompterDriver.openRecorder(extra: ["-uiTestPermissions", "denied"])
        driver.expectStill("opened without the microphone")
        driver.recordAPart("part 1", seconds: 2)
        driver.backFromReview("after part 1")
        driver.throughTheHomeScreen("home while placed")
        driver.expectStill("back while placed")
        // Leaving while it counts in stops the countdown: nothing records unseen.
        driver.app.buttons["prompter.recordButton"].tap()
        driver.throughTheHomeScreen("home in the countdown")
        let afterCountdown = driver.read("back from the countdown")
        XCTAssertFalse(afterCountdown.isRecording, "a take started while Cue was away")
        XCTAssertNil(afterCountdown.countdown, "the countdown went on while Cue was away")
        driver.expectStill("still after the countdown")
        // Leaving mid-take ends the take; its review or the camera answers.
        driver.setCountdown("Off")
        driver.app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(driver.app.element("prompter.recordingBadge").exists(within: 20), "no take")
        sleep(2)
        driver.throughTheHomeScreen("home mid-take")
        // The Simulator's stand-in camera goes on recording while Cue is away (an iPhone's camera stops: `PrompterSoakDeviceUITests`).
        if driver.app.buttons["review.backButton"].exists(within: 10) {
            driver.backFromReview("after the take that left")
        } else if driver.read("camera after the take that left").isRecording {
            driver.expectMoving("still recording after the Home Screen")
            driver.stopTake("stop the take that left")
            driver.backFromReview("after the take that left")
        } else {
            driver.expectStill("camera after the take that left")
        }
        driver.recordAPart("a part after all that", seconds: 2)
        print(driver.report())
    }

    /// Mid-take the finger moves the text (the picture's "tap for controls" area covered it: owner, 1.0.2 and 1.0.3, 17/12/2026), and ⤒
    /// keeps it playing: only Pause pauses.
    func testTheFingerAndBackToTheTopMidTake() {
        var driver = PrompterDriver.openRecorder()
        driver.setCountdown("Off")
        driver.app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(driver.app.element("prompter.recordingBadge").exists(within: 15), "no take")
        driver.expectMoving("recording")
        let before = driver.read("before the finger")
        let text = driver.app.element("prompter.text")
        let start = text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        start.press(forDuration: 0.1, thenDragTo: text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        let after = driver.read("after the finger")
        XCTAssertGreaterThan(after.offset, before.offset + 40, "the finger didn't move the text mid-take")
        XCTAssertTrue(after.isPlaying, "the finger paused the text")
        // A beat, then Steady goes on from where the finger left it.
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertGreaterThan(driver.read("after the beat").offset, after.offset + 3, "the text didn't go on after the finger")
        // ⤒ mid-take (in the recording row): at the top, still playing.
        // Two ⤒: the reading row's (folded away while recording) and the recording row's, the lowest one on screen.
        let tops = driver.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Back to the top'"))
        XCTAssertTrue(tops.firstMatch.exists(within: 5), "no ⤒ while recording")
        let top = tops.allElementsBoundByIndex.filter(\.isHittable).max { $0.frame.minY < $1.frame.minY } ?? tops.firstMatch
        top.tap()
        // Once the video has a take, ⤒ is a menu: its Back to the top item (not the menu button, which has the same label).
        if top.identifier == "prompter.topMenu" {
            let item = driver.app.buttons.matching(
                NSPredicate(format: "identifier != 'prompter.topMenu' AND (label BEGINSWITH 'Back to the top' OR label CONTAINS 'Redo the start')")
            ).firstMatch
            if item.exists(within: 3) { item.tap() } else { print(driver.app.debugDescription) }
        }
        Thread.sleep(forTimeInterval: 0.5)
        let atTop = driver.read("back to the top mid-take")
        XCTAssertTrue(atTop.isPlaying, "⤒ paused the text mid-take")
        XCTAssertLessThan(atTop.offset, after.offset, "⤒ didn't take the text up")
        driver.stopTake("stop")
        print(driver.report())
    }

    /// Studio's bar folds as the text first plays (the speed and the quick adjustments go, the transport stays), at the first-use look and the
    /// largest Dynamic Type. Selfie's sheet gathering into its row is checked by every `recordAPart`.
    func testStudioBarFoldsOnFirstPlay() {
        for size in [nil, "UICTContentSizeCategoryAccessibilityXXXL"] {
            var driver = PrompterDriver.openRecorder(script: "Oat & Co. · sponsored read", look: "firstUse", contentSize: size)
            driver.switchMode(to: "Studio", "to Studio")
            // The sheet's top is its chevron: the controls are laid out whole and only clipped, so the sheet's own frame doesn't shrink.
            let before = driver.sheetTop
            driver.app.buttons["prompter.playButton"].tap()
            let deadline = Date().addingTimeInterval(15)
            var reading = driver.read("Studio play")
            while !reading.isPlaying, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.5)
                reading = driver.read("Studio counting in")
            }
            Thread.sleep(forTimeInterval: 1)
            let folded = driver.sheetTop
            XCTAssertGreaterThan(before, 0)
            XCTAssertGreaterThan(folded, before + 40, "Studio's bar didn't fold (top \(before) → \(folded)) at \(size ?? "the default size")")
            print("PROMPTER · Studio folds: top \(Int(before)) → \(Int(folded)) pt at \(size ?? "the default size")")
            let shot = XCTAttachment(screenshot: driver.app.screenshot())
            shot.name = "studio_folded_\(size ?? "default")"
            shot.lifetime = .keepAlways
            add(shot)
            driver.app.terminate()
        }
    }
}
