//
//  ColorCuesDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Differentiate Without Color (Apple's Accessibility Nutrition Labels): each state of the common tasks where a colour says something, as Cue
/// looks by default and with the setting on (`-uiTestDifferentiateWithoutColor`), a picture and the hierarchy each, named "<state> · default"
/// and "<state> · DWC". `tools/contrast/color_cues.py <result.xcresult>` turns them into contact sheets in grey, deuteranopia and protanopia,
/// and points out a selected and an unselected element that only a colour may tell apart. In memory, seeded, with the sample videos and a
/// remote that connects: nothing stays on the device. `TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>` (the Simulator) also writes the pictures as
/// PNG with their hierarchy, for `tools/contrast/audit.py`.
///
/// Opt-in: `CUE_DEVICE=… scripts/test.sh device-ui ColorCuesDeviceUITests` on the iPhone (Ajustes › Desenvolvedor › Enable UI Automation),
/// `scripts/test.sh only "Cue StudioUITests/ColorCuesDeviceUITests"` in the Simulator: the script turns `TEST_RUNNER_CUE_DWC_UI=1` on.
@MainActor
final class ColorCuesDeviceUITests: XCTestCase {
    /// Cue as it looks by default, and with Differentiate Without Color on: a test each, so each stays well inside its five minutes.
    private enum Look: String {
        case standard = "default"
        case differentiated = "DWC"

        var differentiates: Bool { self == .differentiated }
        var tag: String { rawValue }
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["CUE_DWC_UI"] != nil else {
            throw XCTSkip("Differentiate Without Color's pictures run on demand: TEST_RUNNER_CUE_DWC_UI=1")
        }
    }

    // MARK: - First flight

    func testFirstFlightPicks() { firstFlightPicks(.standard) }

    func testFirstFlightPicksWithDifferentiateWithoutColor() { firstFlightPicks(.differentiated) }

    /// 1.2 with two topics picked (their bars filled, a ✓ with the setting) and 1.3 with a platform picked (its dot, a ✓ with the setting).
    private func firstFlightPicks(_ look: Look) {
        let app = launch(look.differentiates, seeded: false, ["-uiTestOnboarding", "-uiTestOnboardingStep", "universe", "-uiTestPermissions", "granted"])
        tap(app.buttons["onboarding.topic.niche.food"])
        tap(app.buttons["onboarding.topic.niche.fitness"])
        capture(app, "1.2 two topics picked", look.tag)
        tap(app.buttons["onboarding.continue"])
        tap(app.buttons["onboarding.platform.reels"])
        capture(app, "1.3 a platform picked", look.tag)
        app.terminate()
    }

    // MARK: - Scripts

    func testScriptsListSelectAndFilters() { scriptsListSelectAndFilters(.standard) }

    func testScriptsListSelectAndFiltersWithDifferentiateWithoutColor() { scriptsListSelectAndFilters(.differentiated) }

    /// The list (each row's topic bar, with its name on the line with the setting), Select with one script picked, and the filters open.
    private func scriptsListSelectAndFilters(_ look: Look) {
        let app = launch(look.differentiates, ["-uiTestTopics", "fitness,food"])
        XCTAssertTrue(app.buttons["scripts.selectButton"].exists(within: 15))
        capture(app, "Scripts list", look.tag)
        let chosen = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scripts.filter.'")).firstMatch
        tap(chosen)
        capture(app, "Scripts filters open", look.tag)
        chosen.tap()
        app.buttons["scripts.selectButton"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scripts.row.'"))
        tap(rows.element(boundBy: 0))
        capture(app, "Scripts select one picked", look.tag)
        app.terminate()
    }

    func testScriptPagesAndDetails() { scriptPagesAndDetails(.standard) }

    func testScriptPagesAndDetailsWithDifferentiateWithoutColor() { scriptPagesAndDetails(.differentiated) }

    /// A draft's page, a ready one's page, and Script details of the draft, whose hook runs long (its chip orange with a ⚠, for everyone).
    private func scriptPagesAndDetails(_ look: Look) {
        let app = launch(look.differentiates)
        app.openScriptPage(titled: "Oat & Co. · sponsored read")
        XCTAssertTrue(app.pageReadyToggle.exists(within: 5))
        capture(app, "Script page ready", look.tag)
        app.pageBackButton.tap()
        app.openScriptPage(titled: "Cold showers: one month in")
        let hideKeyboard = app.buttons["page.hideKeyboard"]
        if hideKeyboard.exists(within: 3) { hideKeyboard.tap() }
        capture(app, "Script page draft", look.tag)
        let menu = app.buttons["page.menuButton"]
        tap(menu)
        let type = app.buttons["details.type"]
        app.buttons["Script details"].tapMenuItem(opening: type, reopening: menu)
        XCTAssertTrue(app.buttons["detail.blockChip.0"].exists(within: 5), "No Hook chip")
        capture(app, "Script details long hook", look.tag)
        app.terminate()
    }

    func testFindInspiration() { findInspiration(.standard) }

    func testFindInspirationWithDifferentiateWithoutColor() { findInspiration(.differentiated) }

    /// Find inspiration with a topic chosen (violet, a ✓ with the setting) and its row open.
    private func findInspiration(_ look: Look) {
        let app = launch(look.differentiates, ["-uiTestTopics", "fitness,food"])
        app.openIdeas()
        tap(app.buttons["inspiration.filter.all"])
        tap(app.buttons["inspiration.filter.food"])
        XCTAssertTrue(app.buttons["inspiration.filter.food"].isSelected)
        capture(app, "Find inspiration topic chosen", look.tag)
        tap(app.buttons["inspiration.filter.food"])
        XCTAssertTrue(app.buttons["inspiration.filter.all"].exists(within: 3))
        capture(app, "Find inspiration topics open", look.tag)
        app.terminate()
    }

    // MARK: - Recorder

    func testRecorder() { recorder(.standard) }

    func testRecorderWithDifferentiateWithoutColor() { recorder(.differentiated) }

    /// Selfie as it opens (the microphone's dot while no input is connected: a ring with the setting); Studio with a remote connected and
    /// Mirror on (its chips yellow; the remote's a ✓ with the setting); Selfie with both; and while recording.
    private func recorder(_ look: Look) {
        let app = launch(look.differentiates)
        tap(app.buttons["row.recordButton"].firstMatch, within: 15)
        allowSystemAlerts()
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 15), "The recorder didn't open")
        // The camera running (its message gone).
        sleep(2)
        capture(app, "Recorder Selfie", look.tag)
        tap(app.buttons["prompter.moreButton"])
        tap(app.buttons["prompter.moreRemote"])
        tap(app.buttons["remote.connectButton"])
        XCTAssertTrue(app.element("remote.connected").exists(within: 10), "The remote didn't connect")
        tap(app.buttons["sheet.closeButton"].firstMatch)
        XCTAssertTrue(app.element("remote.connected").isGone(within: 5), "Remote Control stayed")
        tap(app.segmentedControls["prompter.mode"].buttons["Studio"])
        XCTAssertTrue(app.buttons["prompter.playButton"].exists(within: 5), "No Studio")
        // Studio's Mirror is the teleprompter's Mirror text, which Selfie reads too.
        let mirror = app.buttons["studio.adjust.mirror"]
        XCTAssertTrue(mirror.exists(within: 5), "No Mirror in Studio")
        if mirror.value as? String != "On" { mirror.tap() }
        XCTAssertTrue(mirror.matches(NSPredicate(format: "value == 'On'"), within: 5), "Mirror didn't turn on")
        capture(app, "Recorder Studio mirror on remote connected", look.tag)
        tap(app.segmentedControls["prompter.mode"].buttons["Selfie"])
        XCTAssertTrue(app.buttons["prompter.recordButton"].exists(within: 10), "No Selfie")
        capture(app, "Recorder Selfie mirrored remote connected", look.tag)
        tap(app.buttons["prompter.recordButton"], within: 10)
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 12), "The take didn't start")
        sleep(2)
        capture(app, "Recording", look.tag)
        app.terminate()
    }

    // MARK: - Review and sharing

    func testReviewAndSharing() { reviewAndSharing(.standard) }

    func testReviewAndSharingWithDifferentiateWithoutColor() { reviewAndSharing(.differentiated) }

    /// A take's review (its best take starred), Pick your best take, the networks with one more picked, and a queue of three at its second
    /// step with TikTok posted.
    private func reviewAndSharing(_ look: Look) {
        let app = launch(look.differentiates, ["-uiTestFakeShareSheet"])
        CueApp.openTake(app)
        let best = app.buttons["review.bestButton"]
        XCTAssertTrue(best.exists(within: 10))
        capture(app, "Review", look.tag)
        tap(app.descendants(matching: .any)["review.takeLabel"].firstMatch)
        tap(app.buttons["Suggest best"])
        XCTAssertTrue(app.element("pick.bestBadge").exists(within: 5), "No Pick your best take")
        capture(app, "Pick best", look.tag)
        app.buttons["pick.use"].tap()
        XCTAssertTrue(app.element("pick.sheet").isGone(within: 5), "Pick your best take stayed")
        tap(app.buttons["review.shareButton"])
        XCTAssertTrue(app.element("shareFlow.start").exists(within: 120), "No networks to share to")
        app.element("shareFlow.network.reels").tap()
        capture(app, "Share networks two picked", look.tag)
        app.element("shareFlow.network.linkedin").tap()
        app.buttons["shareFlow.start"].tap()
        XCTAssertTrue(waitAllowingPhotos(for: app.buttons["shareFlow.explainerStart"]))
        app.buttons["shareFlow.explainerStart"].tap()
        tap(app.buttons["shareFlow.send"])
        tap(app.buttons["debug.share.complete"], within: 20)
        XCTAssertTrue(app.buttons["shareFlow.live"].exists(within: 20), "No Posted on TikTok?")
        capture(app, "Share queue posted on 1 of 3", look.tag)
        app.buttons["shareFlow.live"].tap()
        XCTAssertTrue(app.element("shareFlow.position").matches(NSPredicate(format: "label == '2 OF 3'"), within: 20), "No second step")
        capture(app, "Share queue step 2 of 3", look.tag)
        app.terminate()
    }

    // MARK: - Quick edit

    func testEditorTimeline() { editorTimeline(.standard) }

    func testEditorTimelineWithDifferentiateWithoutColor() { editorTimeline(.differentiated) }

    /// The timeline with a clip picked, a text picked, a cut's transition and a text's keyframe (its diamond), and Text style's colours.
    private func editorTimeline(_ look: Look) {
        let app = EditorApp.open(demo: true, arguments: look.differentiates ? ["-uiTestDifferentiateWithoutColor"] : [])
        capture(app, "Editor", look.tag)
        EditorApp.mainTrack(app, at: 0.75).tap()
        XCTAssertTrue(app.buttons["edit.toolbar.split"].exists(within: 5), "No clip picked")
        capture(app, "Timeline clip picked", look.tag)
        back(app)
        // The title runs 0.2–3.8 s, the playhead at 0 in the middle: 2 s on is 88 pt to its right (44 pt a second).
        let timeline = app.element("edit.timeline")
        EditorApp.showEveryTrack(app)
        timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 2 * 44, dy: EditorApp.trackMiddle(1, of: 5, in: timeline))).tap()
        XCTAssertTrue(app.buttons["edit.toolbar.editText"].exists(within: 5), "No text picked")
        capture(app, "Timeline text picked", look.tag)
        back(app)
        EditorApp.goToCaption(app, 2)
        EditorApp.tapTool(app, "split")
        back(app)
        EditorApp.mainTrack(app, at: 0.5).tap()
        XCTAssertTrue(app.buttons["edit.transition.zoom"].exists(within: 5), "No transition picked")
        capture(app, "Timeline cut transition", look.tag)
        apply(app)
        back(app)
        EditorApp.tapTool(app, "text")
        EditorApp.tapTool(app, "styleAll")
        tap(app.buttons["edit.style.scope.selected"])
        EditorApp.showTextTab(app, "motion")
        tap(app.buttons["edit.keyframe.toggle"])
        capture(app, "Text keyframe", look.tag)
        EditorApp.showTextTab(app, "color")
        XCTAssertTrue(app.buttons["edit.textColor.white"].exists(within: 5), "No colours")
        capture(app, "Text style colours", look.tag)
        app.terminate()
    }

    func testEditorPanels() { editorPanels(.standard) }

    func testEditorPanelsWithDifferentiateWithoutColor() { editorPanels(.differentiated) }

    /// Clean up's pauses and its Text tab (a marked pause yellow, a ✓ with the setting), the captions with the playhead in a line (that
    /// line yellow, a ▶ with the setting; VoiceOver hears "Playing" either way), and Select with Emphasize line on.
    private func editorPanels(_ look: Look) {
        let app = EditorApp.open(
            demo: true, arguments: ["-uiTestDemoTranscript"] + (look.differentiates ? ["-uiTestDifferentiateWithoutColor"] : [])
        )
        EditorApp.tapTool(app, "pauses")
        XCTAssertTrue(app.element("edit.pause.0").exists(within: 5), "No pauses")
        capture(app, "Clean up pauses", look.tag)
        tap(app.buttons["edit.panel.tab.transcript"])
        capture(app, "Clean up Text", look.tag)
        apply(app)
        back(app)
        EditorApp.tapTool(app, "captions")
        XCTAssertTrue(app.element("edit.captionLine.0").exists(within: 5), "No caption lines")
        // The line under the playhead is the one playing (the Simulator plays no time, so the playhead is moved into one: about 3 s in,
        // the middle of the second line, which the panel shows whole).
        EditorApp.scrub(app, points: 140)
        let playing = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'edit.captionLine.' AND value == 'Playing'")).firstMatch
        XCTAssertTrue(playing.exists(within: 5), "No caption line says it is playing")
        XCTAssertLessThanOrEqual(playing.frame.maxY, app.windows.firstMatch.frame.maxY, "The playing line is off the picture")
        capture(app, "Captions line playing", look.tag)
        EditorApp.captionsMenu(app, "edit.captionsSelect").tap()
        tap(app.buttons["edit.captionPicks.all"])
        let emphasis = app.descendants(matching: .any)["edit.captionPicks.emphasis"]
        tap(emphasis)
        XCTAssertTrue(["On", "1"].contains(emphasis.value as? String ?? ""), "Emphasize line didn't turn on")
        capture(app, "Captions emphasize on", look.tag)
        app.terminate()
    }

    // MARK: - Paywall

    func testPaywallPlans() { paywallPlans(.standard) }

    func testPaywallPlansWithDifferentiateWithoutColor() { paywallPlans(.differentiated) }

    /// The plans: yearly chosen, then monthly (the yellow ring; with the setting, its ✓).
    private func paywallPlans(_ look: Look) {
        let app = launch(look.differentiates)
        let profile = app.cueTabs["Profile"]
        tap(profile, within: 15)
        let upgrade = app.buttons["profile.upgradeButton"]
        XCTAssertTrue(upgrade.exists(within: 8))
        app.scroll(to: upgrade)
        upgrade.tap()
        let monthly = app.buttons["paywall.plan.monthly"]
        XCTAssertTrue(monthly.exists(within: 8), "No plans")
        // The opening takes 2.4 s: the plans arrive with it.
        sleep(3)
        capture(app, "Paywall yearly", look.tag)
        monthly.tap()
        XCTAssertTrue(monthly.matches(NSPredicate(format: "isSelected == true"), within: 5))
        capture(app, "Paywall monthly", look.tag)
        app.terminate()
    }

    // MARK: - Settings, Profile and Your universe

    func testSettingsProfileAndUniverse() { settingsProfileAndUniverse(.standard) }

    func testSettingsProfileAndUniverseWithDifferentiateWithoutColor() { settingsProfileAndUniverse(.differentiated) }

    /// Settings, the creation routine's days (on in yellow, underlined with the setting), the app icons, Profile and Your universe.
    private func settingsProfileAndUniverse(_ look: Look) {
        let app = launch(look.differentiates, ["-uiTestUniverse", "sample"])
        let settings = app.cueTabs["Settings"]
        tap(settings, within: 15)
        XCTAssertTrue(app.element("settings.recording").exists(within: 8))
        capture(app, "Settings", look.tag)
        let notifications = app.element("settings.notifications")
        app.scroll(to: notifications)
        notifications.tap()
        XCTAssertTrue(app.element("notifications.screen").exists(within: 5))
        flip(app.switches["notifications.permission"])
        XCTAssertTrue(app.switches["notifications.permission"].matches(NSPredicate(format: "value == '1'"), within: 10))
        flip(app.switches["notifications.group.routine"])
        XCTAssertTrue(app.element("notifications.routine.day.2").exists(within: 5), "No routine days")
        capture(app, "Notifications routine", look.tag)
        settings.tap()
        let personalize = app.element("settings.personalize")
        XCTAssertTrue(app.element("settings.recording").exists(within: 8))
        app.scroll(to: personalize)
        personalize.tap()
        XCTAssertTrue(app.buttons["settings.appIcon.standard"].exists(within: 5))
        capture(app, "App icon picker", look.tag)
        app.cueTabs["Profile"].tap()
        let link = app.element("profile.universeLink")
        XCTAssertTrue(link.exists(within: 8))
        capture(app, "Profile", look.tag)
        link.tap()
        XCTAssertTrue(app.element("universe.screen").exists(within: 5))
        sleep(2)
        capture(app, "Your universe", look.tag)
        app.terminate()
    }

    // MARK: - Helpers

    /// Cue in memory with the sample scripts and videos, a remote that connects, and Differentiate Without Color on or as the device has it.
    /// In the Simulator the camera records with no hardware.
    private func launch(_ differentiates: Bool, seeded: Bool = true, _ extra: [String] = []) -> XCUIApplication {
        var arguments = extra
        if differentiates { arguments.append("-uiTestDifferentiateWithoutColor") }
        #if targetEnvironment(simulator)
        arguments.append("-uiTestDemoCamera")
        #endif
        return CueApp.launch(seeded: seeded, sampleVideo: seeded, remoteConnects: true, extraArguments: arguments)
    }

    private func tap(_ element: XCUIElement, within timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists(within: timeout), "\(element) isn't there", file: file, line: line)
        element.tap()
    }

    /// The editor's ‹ back to the main tools, when it is there.
    private func back(_ app: XCUIApplication) {
        let back = app.buttons["edit.toolbar.back"]
        if back.exists(within: 2) { back.tap() }
    }

    /// A panel's ✓, when it has one.
    private func apply(_ app: XCUIApplication) {
        let apply = app.buttons["edit.panel.apply"]
        if apply.exists(within: 2) { apply.tap() }
    }

    /// A two-line switch is flipped on its control, not its label (a tap in the middle hits the words).
    private func flip(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.exists(within: 5), "\(toggle) isn't there")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    /// The picture (PNG) and the hierarchy, named "<state> · <look>", kept in the result bundle; also written to
    /// `TEST_RUNNER_CUE_SCREENSHOT_DIR` when the run names one.
    private func capture(_ app: XCUIApplication, _ state: String, _ look: String) {
        let name = "\(state) · \(look)"
        // What a tap set going (a sheet, a tint, a spring) settles first.
        sleep(1)
        let picture = XCTAttachment(data: app.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + " hierarchy"
        tree.lifetime = .keepAlways
        add(tree)
        try? ScreenFolder.save(app, name, settle: 0, hierarchy: true)
    }
}
