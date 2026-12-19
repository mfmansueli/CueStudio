//
//  PrompterUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Opening the prompter in Studio and Selfie mode.
@MainActor
final class PrompterUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testStudioModePlaysAndOpensDisplaySettings() {
        let app = CueApp.launch(seeded: true)
        app.openStudio(titled: "Oat & Co. · sponsored read")

        let play = app.buttons["prompter.playButton"]
        XCTAssertTrue(play.exists(within: 5))
        XCTAssertEqual(play.label, "Play")
        play.tap()
        // From the top it counts down first (3 s by default), then plays.
        let playing = NSPredicate(format: "label == 'Pause'")
        XCTAssertTrue(play.matches(playing, within: 10))
        play.tap()

        // The first play folds the adjustments into the bar; the chevron brings Aa back.
        bringStudioBarOut(app)
        let display = app.buttons["prompter.displayButton"]
        waitUntilHittable(display)
        display.tap()
        let done = app.buttons["display.doneButton"]
        XCTAssertTrue(done.exists(within: 5))
        done.tap()

        app.buttons["prompter.closeButton"].tap()
        XCTAssertTrue(app.staticTexts["Oat & Co. · sponsored read"].exists(within: 5))
    }

    func testStudioSwitchesToVoiceFollowing() {
        // Voice Following is the default; the simulator can't recognize speech, so the recognition is scripted: it listens and hears nothing.
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestVoiceFollowing", "listening"])
        app.openStudio(titled: "Oat & Co. · sponsored read")

        let mode = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch
        XCTAssertTrue(app.element("prompter.voiceIndicator").exists(within: 5))
        XCTAssertFalse(app.element("prompter.speedSlider").exists)
        XCTAssertTrue(app.buttons["prompter.backButton"].exists)
        XCTAssertTrue(app.buttons["prompter.forwardButton"].exists)
        mode.buttons["Steady"].tap()
        XCTAssertTrue(app.element("prompter.speedSlider").exists(within: 5))
        XCTAssertFalse(app.element("prompter.voiceIndicator").exists)
        mode.buttons["Voice"].tap()
        allowMicrophoneIfAsked()
        XCTAssertTrue(app.element("prompter.voiceIndicator").exists(within: 5))
        XCTAssertFalse(app.element("prompter.speedSlider").exists)
        let play = app.buttons["prompter.playButton"]
        play.tap()
        // From the top it counts down first (a tap then would cancel it); the first play folds the voice line into the bar, and the chevron
        // brings it back.
        XCTAssertTrue(play.matches(NSPredicate(format: "label == 'Pause'"), within: 10))
        bringStudioBarOut(app)
        let status = app.element("prompter.voiceStatus")
        XCTAssertTrue(status.matches(NSPredicate(format: "label == 'Follows your words'"), within: 10))
        play.tap()
        app.buttons["prompter.closeButton"].tap()
        XCTAssertTrue(app.staticTexts["Oat & Co. · sponsored read"].exists(within: 5))
    }

    func testVoiceFollowingIsOneTapInTheToolbar() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestVoiceFollowing", "listening"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        // It opens in Voice Following, the default, waiting for the creator to play.
        let mode = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch
        let voice = mode.buttons["Voice"]
        XCTAssertTrue(voice.exists(within: 5))
        allowMicrophoneIfAsked()
        let indicator = app.element("prompter.voiceIndicator")
        XCTAssertTrue(indicator.exists(within: 5))
        XCTAssertTrue(voice.isSelected)
        XCTAssertTrue(indicator.matches(NSPredicate(format: "value == 'Paused'"), within: 10))
        let speed = app.element("prompter.speedSlider")
        XCTAssertFalse(speed.exists)

        mode.buttons["Steady"].tap()
        XCTAssertFalse(app.element("prompter.voiceIndicator").exists(within: 2))
        XCTAssertTrue(speed.exists(within: 5))
        // The natural pace: 1×.
        XCTAssertEqual(speed.value as? String, "1×")
        voice.tap()
        XCTAssertTrue(indicator.exists(within: 5))
        XCTAssertFalse(speed.exists)
        app.buttons["prompter.closeButton"].tap()
        XCTAssertTrue(record.exists(within: 5))
    }

    func testWhereTheVoiceCantBeFollowedTheTextReadsSteadyAndSaysWhy() {
        // This iPhone can't follow the words: the session reads Steady and its toast says why. It never claims to follow them.
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestVoiceFollowing", "unavailable"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        // Said as the prompter opens, while the toast is up.
        XCTAssertTrue(EditorApp.toastSays(app, "No speech recognition here", timeout: 10))
        allowMicrophoneIfAsked()
        XCTAssertTrue(app.element("prompter.speedSlider").exists(within: 5))
        XCTAssertFalse(app.element("prompter.voiceIndicator").exists)
        XCTAssertTrue(app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons["Steady"].isSelected)
        app.buttons["prompter.closeButton"].tap()
        XCTAssertTrue(record.exists(within: 5))
    }

    func testReadingLineMovesFromThePrompterPageAndResetsToRecommended() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        let handle = app.element("prompter.readingLineHandle")
        XCTAssertTrue(handle.exists(within: 5))
        // Where the line rests the first time: by the camera, just under the top bar (10% of the screen).
        handle.waitUntilStill()
        let lineY = handle.frame.midY
        app.buttons["prompter.displayButton"].tap()
        let position = app.sliders["settings.readingLinePosition"]
        XCTAssertTrue(app.element("settings.followVoice").exists(within: 5))
        // The reading line is in Aa › Window.
        aaTab(app, "Window")
        // The list is under the sheet's handle: drag from its lower half, where the rows are, along the left edge (the sliders' thumbs
        // in the middle would take the drag).
        // Clear of the bottom edge too: on the iPhone 18 Pro Max the slider first rests over the home indicator, where its sideways drag
        // switches to the previous app instead of moving the thumb (18/12/2026).
        let clearOfBottom = app.frame.maxY - 140
        for _ in 0..<6 where !(position.exists && position.isHittable && position.frame.maxY < clearOfBottom) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.85))
            from.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.55)))
        }
        XCTAssertTrue(position.exists(within: 5))
        position.waitUntilStill()
        XCTAssertLessThan(position.frame.maxY, clearOfBottom, "The slider is still over the home indicator")
        position.adjust(toNormalizedSliderPosition: 0.9)
        XCTAssertNotEqual(handle.frame.midY, lineY, accuracy: 1)
        let movedY = handle.frame.midY

        // Under the fold on the larger iPhones (the Pro Max's list hasn't built the row yet): brought up first.
        let reset = app.element("settings.resetReadingLine")
        if !(reset.exists && reset.isHittable) { app.scroll(to: reset) }
        XCTAssertTrue(reset.exists(within: 5))
        reset.tap()
        // The line glides back up to where it is recommended, just under the lens: at or a little below the first one, far above the moved one.
        let recommendedY = (lineY - 2)...(lineY + 40)
        XCTAssertTrue(waitUntil(4) { recommendedY.contains(handle.frame.midY) }, "The reading line didn't glide back")
        XCTAssertLessThan(handle.frame.midY, movedY - 100)
        app.buttons["display.doneButton"].tap()
    }

    func testTextWindowResizesFromItsCornerAndResetsOnDoubleTap() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        let handle = app.element("prompter.textWindowResizeHandle")
        XCTAssertTrue(handle.exists(within: 5))
        let original = handle.value as? String
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -90, dy: -120)))
        XCTAssertNotEqual(handle.value as? String, original, "dragging the corner changes the window")

        handle.doubleTap()
        XCTAssertEqual(handle.value as? String, original, "a double-tap puts the original size back")

        // Nothing resizes while a sheet is open. Aa's Prompter page has no preview: the real text window is right behind the sheet
        // (`DESIGN_PROJECT.md` §22).
        app.buttons["prompter.displayButton"].tap()
        XCTAssertTrue(app.buttons["display.doneButton"].exists(within: 5))
        XCTAssertFalse(handle.exists)
        XCTAssertFalse(app.element("settings.prompterPreview").exists, "Aa's Prompter page shows a preview over the real text")
        app.buttons["display.doneButton"].tap()
    }

    /// Aa › Window's safe zone: the recording's network or Custom, whose margins show only once picked.
    func testCustomSafeZoneFromAaWindow() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        XCTAssertTrue(app.buttons["prompter.displayButton"].exists(within: 5))
        app.buttons["prompter.displayButton"].tap()
        XCTAssertTrue(app.element("settings.followVoice").exists(within: 5))
        aaTab(app, "Window")
        // The sheet is the lower part of the screen (the text window stays above it): the swipes go to its list, which is short, so they
        // are quick ones. `isHittable` says yes for a row past the sheet's bottom: its place on screen is what counts.
        let picker = app.segmentedControls["display.safeZonePicker"]
        let page = app.collectionViews["settings.prompterPage"]
        let bottom = app.windows.firstMatch.frame.maxY - 40
        for _ in 0..<12 where !(picker.exists && picker.frame.maxY < bottom) {
            page.swipeUp(velocity: .fast)
        }
        XCTAssertLessThan(picker.frame.maxY, bottom, "The safe zone isn't reachable in the sheet")
        // The seeded script is for TikTok: its zone, then Custom.
        XCTAssertTrue(picker.buttons["TikTok"].isSelected)
        XCTAssertFalse(app.element("settings.safeZoneMargin.top").exists)
        picker.buttons["Custom"].tap()
        XCTAssertTrue(picker.buttons["Custom"].isSelected)
        // The margins come in right under the picker (a fast swipe would carry them past the top of the short sheet).
        let top = app.element("settings.safeZoneMargin.top")
        XCTAssertTrue(top.exists(within: 5))
        picker.buttons["TikTok"].tap()
        XCTAssertTrue(top.isGone(within: 5))
    }

    /// The Aa sheet's tabs: Selfie has Reading | Text | Window | Camera, and the countdown isn't among them.
    func testSelfieAaHasItsFourTabsAndNoCountdown() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        app.buttons["prompter.displayButton"].tap()
        let tabs = app.segmentedControls["display.tabs"]
        XCTAssertTrue(tabs.exists(within: 5))
        XCTAssertEqual(tabs.buttons.count, 4)
        for name in ["Reading", "Text", "Window", "Camera"] {
            XCTAssertTrue(tabs.buttons[name].exists, "Missing the \(name) tab")
        }
        for name in ["Reading", "Text", "Window", "Camera"] {
            tabs.buttons[name].tap()
            XCTAssertFalse(app.element("settings.countdownBeforePlay").exists, "Selfie's Aa has the countdown in \(name)")
        }
        app.buttons["display.doneButton"].tap()
    }

    func testPlatformChipOpensCreateFor() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        // With a script the chip is the platform ("● TikTok"): "Create for", the network as its value.
        let chip = app.buttons["prompter.aspectButton"]
        XCTAssertTrue(chip.exists(within: 5))
        XCTAssertEqual(chip.label, "Create for")
        XCTAssertEqual(chip.value as? String, "TikTok")
        chip.tap()
        let youtube = app.buttons["destination.youtube"]
        XCTAssertTrue(youtube.exists(within: 5))
        youtube.tap()
        // The toast is brief; the chip is the lasting proof the platform changed.
        let youtubeChip = app.buttons.matching(NSPredicate(format: "identifier == 'prompter.aspectButton' AND value == 'YouTube'")).firstMatch
        XCTAssertTrue(youtubeChip.exists(within: 5))
        // YouTube's 16:9 · 4K · 24 fps is offered, not applied: the frame (in the setup line) stays 9:16 until the creator picks.
        let setup = app.buttons["prompter.setupButton"]
        XCTAssertTrue((setup.value as? String ?? "").contains("9:16"))
        // The card lists each change against what is on screen, and Keep as is next to Use Recommended.
        // VoiceOver reads the title, then each line whole ("Frame, 9:16 → 16:9").
        let frame = app.element("setup.change.format")
        XCTAssertTrue(frame.exists(within: 5))
        XCTAssertTrue(frame.label.contains("Frame") && frame.label.contains("9:16 → 16:9"), frame.label)
        XCTAssertTrue(app.buttons["prompter.keepSetupButton"].exists)
        XCTAssertEqual(app.buttons["prompter.keepSetupButton"].label, "Keep as is")
        let use = app.buttons["prompter.useRecommendedButton"]
        XCTAssertTrue(use.exists(within: 5))
        XCTAssertEqual(use.label, "Use Recommended")
        use.tap()
        let landscape = app.buttons.matching(NSPredicate(format: "identifier == 'prompter.setupButton' AND value CONTAINS '16:9'")).firstMatch
        XCTAssertTrue(landscape.exists(within: 5))
        app.buttons["prompter.closeButton"].tap()
    }

    func testMicrophonePillPicksTheAudioInput() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        allowMicrophoneIfAsked()

        let pill = app.buttons["prompter.audioInputButton"]
        XCTAssertTrue(pill.exists(within: 5))
        pill.tap()
        XCTAssertTrue(app.staticTexts["Audio Input"].exists(within: 5))
        // The recorder's one microphone list: Automatic first, the same as Camera › Recording (where the microphone is allowed; the
        // Simulator may not allow it, and then the sheet says why).
        if !app.buttons["Open Settings"].exists(within: 2) {
            XCTAssertTrue(app.buttons["audioInput.automatic"].exists(within: 5))
        }

        // Whatever the Simulator offers: picking an input closes the sheet and the pill names it.
        let option = app.buttons.matching(identifier: "audioInput.option").firstMatch
        if option.exists(within: 2) {
            let name = option.label.components(separatedBy: ",").first ?? option.label
            option.tap()
            XCTAssertTrue(app.staticTexts["Audio Input"].isGone(within: 5))
            XCTAssertEqual(pill.value as? String, name)
        } else {
            app.buttons.matching(NSPredicate(format: "label == 'Close' AND identifier != 'prompter.closeButton'")).firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Audio Input"].isGone(within: 5))
        }
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists)
        app.buttons["prompter.closeButton"].tap()
    }

    /// The toolbar's "•••" holds what has no room on the bar: Countdown and Remote Control. "This take" opens from the setup pill.
    func testMoreMenuHoldsCountdownAndRemoteControl() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        let more = app.buttons["prompter.moreButton"]
        XCTAssertTrue(more.exists(within: 5))
        more.tap()
        XCTAssertTrue(app.buttons["prompter.moreRemote"].exists(within: 5))
        // Closes the menu.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        XCTAssertTrue(app.buttons["prompter.moreRemote"].isGone(within: 5))
        app.buttons["prompter.setupButton"].tap()
        XCTAssertTrue(app.buttons["sheet.closeButton"].exists(within: 5))
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(app.buttons["sheet.closeButton"].isGone(within: 5))
        app.buttons["prompter.closeButton"].tap()
    }

    /// The v26 toolbar: Voice | Steady with back to the top, play and Aa, the speed slider, the HUD
    /// line with the microphone and the setup, and the capture row.
    func testTheToolbarHasTheV26Controls() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        XCTAssertTrue(app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons["Voice"].exists(within: 5))
        // The system's segmented control: each segment says its short name.
        XCTAssertEqual(app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons["Voice"].label, "Voice")
        XCTAssertTrue(app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons["Steady"].exists)
        for id in ["prompter.playButton", "prompter.displayButton", "prompter.audioInputButton", "prompter.setupButton",
                   "prompter.cameraSettingsButton", "prompter.recordButton", "prompter.moreButton", "prompter.lastTakeButton",
        ] {
            XCTAssertTrue(app.element(id).exists, "Missing \(id)")
        }
        // The speed is the system's slider (`LabeledSlider`): moving it changes the speed.
        let speed = app.sliders["prompter.speedSlider"]
        XCTAssertTrue(speed.exists)
        let before = speed.value as? String
        speed.adjust(toNormalizedSliderPosition: 0.8)
        XCTAssertNotEqual(speed.value as? String, before)
        // The same ends as Settings › Prompter: 0.2× to 2×.
        speed.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(speed.value as? String, "2×")
        // The region decides the separator ("0.2×", "0,2×").
        let lowest = ["0.2×", "0,2×"]
        speed.adjust(toNormalizedSliderPosition: 0)
        // On a stepped slider the position `adjust` lands on can round to the second stop (0.3× on an iPhone 18 Pro Max, 18/12/2026):
        // the thumb, near the left end, is dragged past it, where the slider holds at its first stop.
        for _ in 0..<3 where !lowest.contains(speed.value as? String ?? "") {
            let thumb = speed.coordinate(withNormalizedOffset: CGVector(dx: max(0.04, speed.normalizedSliderPosition), dy: 0.5))
            thumb.press(forDuration: 0.1, thenDragTo: speed.coordinate(withNormalizedOffset: CGVector(dx: -0.3, dy: 0.5)))
        }
        XCTAssertTrue(lowest.contains(speed.value as? String ?? ""), "\(String(describing: speed.value))")
        app.buttons["prompter.closeButton"].tap()
    }

    func testSelfieModeSwitchesToStudio() throws {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        // The Simulator has no camera, so Cue explains instead of showing a feed.
        if !app.descendants(matching: .any)["camera.unavailableMessage"].exists(within: 5) {
            throw XCTSkip("A camera is available; this check is for devices without one.")
        }
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists)
        app.segmentedControls["prompter.mode"].buttons["Studio"].tap()
        XCTAssertTrue(app.buttons["prompter.playButton"].exists(within: 5))
        app.buttons["prompter.closeButton"].tap()
    }

    func testCameraSettingsStopBelowTheScript() {
        let app = CueApp.launch(seeded: true)
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()

        let script = app.descendants(matching: .any)["prompter.text"]
        XCTAssertTrue(script.exists(within: 5))
        let scriptBottom = script.frame.maxY

        app.buttons["prompter.cameraSettingsButton"].tap()
        let done = app.buttons["camera.doneButton"]
        XCTAssertTrue(done.exists(within: 5))
        XCTAssertGreaterThan(done.frame.minY, scriptBottom)

        // Pulling the sheet up doesn't let it grow over the script.
        let header = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: done.frame.minX - 40, dy: done.frame.midY))
        header.press(forDuration: 0.1, thenDragTo: header.withOffset(CGVector(dx: 0, dy: -400)))
        XCTAssertGreaterThan(done.frame.minY, scriptBottom)

        done.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 5))
    }

    // MARK: - Helpers

    /// The first play folds Studio's adjustments and speed (or voice line) into the bar (`StudioControlPanel`); the chevron brings them back.
    private func bringStudioBarOut(_ app: XCUIApplication) {
        let handle = app.element("prompter.sheetHandle")
        XCTAssertTrue(handle.exists(within: 5))
        XCTAssertTrue(handle.matches(NSPredicate(format: "value == 'Hidden'"), within: 5), "The bar didn't fold for the first play")
        handle.tap()
        XCTAssertTrue(handle.matches(NSPredicate(format: "value == 'Shown'"), within: 5), "The chevron didn't bring the bar back")
    }

    private func waitUntilHittable(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.matches(NSPredicate(format: "hittable == true"), within: 5), "\(element) can't be tapped", file: file, line: line)
    }

    /// Voice follow listens to the microphone; the Simulator asks once.
    private func allowMicrophoneIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.exists(within: 3) {
            allow.tap()
        }
    }

    /// Picks one of the Aa sheet's tabs (the system's segmented control on top).
    private func aaTab(_ app: XCUIApplication, _ name: String) {
        let tab = app.segmentedControls["display.tabs"].buttons[name]
        XCTAssertTrue(tab.exists(within: 5), "No \(name) tab in Aa")
        tab.tap()
    }
}
