//
//  LargerTextUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Larger Text (Apple's Accessibility Nutrition Labels): the common tasks at the third accessibility size, where body text passes 200% (40 pt
/// over 17). On each screen Xcode's audit finds no clipped text, the primary action is on the screen and can be tapped (after a scroll where
/// the screen scrolls), and the text really grows: a line at AX3 is at least twice as tall as at the default size. The audit's `dynamicType`
/// rule is only reported (attached, never a failure): it can't tell a size the app grows itself (`cueFont`) from a fixed one, and the bars that
/// keep their size on purpose show the Large Content Viewer instead (`DESIGN_PROJECT` §53). The whole class also runs on the iPhone SE:
/// `CUE_SIMULATOR="Cue v10 iPhone SE" scripts/test.sh only "Cue StudioUITests/LargerTextUITests"`.
@MainActor
final class LargerTextUITests: XCTestCase {
    /// The third accessibility size (AX3), the app's largest (`RootView`).
    static let ax3 = "UICTContentSizeCategoryAccessibilityXL"
    /// The default text size.
    static let standard = "UICTContentSizeCategoryL"

    override func setUp() {
        continueAfterFailure = true
    }

    // MARK: - Scripts

    /// Scripts with an idea typed in the dock, Find inspiration, and a script's page with its text.
    func testScriptsAndAScriptsPage() throws {
        let app = CueApp.launch(seeded: true, contentSize: Self.ax3)
        let field = app.descendants(matching: .any)["scripts.promptCard"].firstMatch
        XCTAssertTrue(field.exists(within: 20), "No dock")
        var found = try audit(app, "Scripts")
        let ideaField = app.textViews["ideaCard.field"].exists ? app.textViews["ideaCard.field"] : app.textFields["ideaCard.field"]
        XCTAssertTrue(ideaField.exists(within: 5), "No idea field")
        ideaField.tap()
        ideaField.typeText("Slow mornings with a film camera and a long walk")
        let send = app.buttons["ideaCard.submit"]
        XCTAssertTrue(send.exists(within: 3))
        assertInReach(app, send, "Write it, with an idea typed")
        found += try audit(app, "Scripts › an idea typed")
        app.terminate()
        // A fresh Scripts, the dock at rest: Find inspiration, then a script's page.
        let page = CueApp.launch(seeded: true, contentSize: Self.ax3)
        let bulb = page.buttons["ideaCard.inspirationButton"]
        if bulb.exists(within: 20), bulb.isHittable {
            bulb.tap()
            let use = page.buttons["inspiration.use"]
            XCTAssertTrue(use.exists(within: 10), "No Start with it")
            sleep(2)
            found += try audit(page, "Find inspiration")
            reveal(page, use)
            assertInReach(page, use, "Start with it")
            page.buttons["sheet.closeButton"].firstMatch.tap()
            XCTAssertTrue(use.isGone(within: 5), "Find inspiration didn't close")
            sleep(1)
        }
        // The list scrolls above the dock (on an SE at AX3 the dock takes the lower half): dragged there, not through the middle.
        let row = page.staticTexts["Unboxing the Lumen desk lamp"]
        _ = page.buttons["scripts.selectButton"].exists(within: 15)
        let window = page.windows.firstMatch.frame
        let top = page.navigationBars.firstMatch.frame.maxY + 10
        for _ in 0..<14 {
            let middle = row.exists ? row.frame.midY : window.maxY
            guard middle < top || middle > window.height * 0.5 else { break }
            let distance = middle < top ? top - middle + 40 : -min(150, middle - window.height * 0.35)
            let from = page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        row.tap()
        XCTAssertTrue(page.pageBackButton.exists(within: 5), "No page for the Lumen desk lamp")
        sleep(1)
        found += try audit(page, "Script page")
        assertNone(found)
    }

    // MARK: - Takes, the review and Ready to travel

    /// Takes, a take's review (Edit, Save and Share in reach, scrolling the controls when they don't fit), Export options, and Ready to
    /// travel once the video is made.
    func testTakesTheReviewAndReadyToTravel() throws {
        let app = CueApp.launch(seeded: true, sampleVideo: true, contentSize: Self.ax3)
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 15))
        takes.tap()
        XCTAssertTrue(app.takeRow().exists(within: 8))
        var found = try audit(app, "Takes")
        app.takeRow().tap()
        let controls = app.descendants(matching: .any)["review.controls"].firstMatch
        XCTAssertTrue(controls.exists(within: 8), "The review's controls don't scroll at AX3")
        sleep(1)
        found += try audit(app, "Review")
        for id in ["review.editButton", "review.saveButton", "review.shareButton"] {
            let button = app.buttons[id]
            reveal(app, button, in: controls)
            assertInReach(app, button, id)
        }
        found += try audit(app, "Review, scrolled")
        let options = app.buttons["review.exportOptions"]
        reveal(app, options, in: controls)
        options.tap()
        XCTAssertTrue(app.switches["share.captionsToggle"].exists(within: 5), "No Export options")
        sleep(1)
        // A half-height sheet floats a little smaller than its layout (the audit would take every word for cut): pulled up to full height first.
        expandSheet(app)
        found += try audit(app, "Export options")
        app.buttons["sheet.closeButton"].firstMatch.tap()
        sleep(1)
        let share = app.buttons["review.shareButton"]
        reveal(app, share, in: controls)
        share.tap()
        // Ready to travel opens with its networks over it.
        let ready = app.descendants(matching: .any)["ready.sheet"]
        XCTAssertTrue(ready.exists(within: 120), "Ready to travel never opened")
        let start = app.buttons["shareFlow.start"]
        XCTAssertTrue(start.exists(within: 10), "No networks over Ready to travel")
        sleep(2)
        found += try audit(app, "Ready to travel › the networks")
        // Export options as the sheet's next step, full size (Options · 1080p is at its top).
        let shareOptions = app.buttons["shareFlow.options"]
        assertInReach(app, shareOptions, "Options · 1080p")
        shareOptions.tap()
        XCTAssertTrue(app.switches["share.captionsToggle"].exists(within: 5), "No Export options in the networks' sheet")
        sleep(1)
        expandSheet(app)
        found += try audit(app, "Ready to travel › Export options")
        app.buttons["exportOptions.back"].tap()
        XCTAssertTrue(start.exists(within: 5))
        sleep(1)
        reveal(app, start)
        assertInReach(app, start, "The networks › Share")
        app.buttons["sheet.closeButton"].firstMatch.tap()
        XCTAssertTrue(start.isGone(within: 5), "The networks didn't close")
        sleep(1)
        found += try audit(app, "Ready to travel")
        for id in ["ready.shareButton", "ready.saveButton", "ready.closeButton"] {
            assertInReach(app, app.buttons[id], id)
        }
        assertNone(found)
    }

    /// The first post's send-off (8.2) at AX3 is its end standing still: the words scroll, Share again and Done are in reach.
    func testTheSendOff() throws {
        let app = recordFirstTake(animations: true, contentSize: Self.ax3)
        let controls = app.descendants(matching: .any)["review.controls"].firstMatch
        reveal(app, app.buttons["review.shareButton"], in: controls)
        postRightAway(app)
        sleep(2)
        let found = try audit(app, "Send-off")
        for id in ["sendoff.shareAgain", "sendoff.done"] {
            assertInReach(app, app.buttons[id], id)
        }
        let universe = app.buttons["sendoff.universeLink"]
        reveal(app, universe)
        assertInReach(app, universe, "The link to the universe")
        assertNone(found)
    }

    // MARK: - Pro

    /// The paywall: the plans, Buy and the small print scroll with the rest, and Buy is in reach.
    func testThePaywall() throws {
        let app = CueApp.launch(seeded: true, contentSize: Self.ax3)
        let profile = app.cueTabs["Profile"]
        XCTAssertTrue(profile.exists(within: 15))
        profile.tap()
        let upgrade = app.buttons["profile.upgradeButton"]
        XCTAssertTrue(upgrade.exists(within: 8))
        app.scroll(to: upgrade)
        upgrade.tap()
        XCTAssertTrue(app.descendants(matching: .any)["paywall.benefits"].firstMatch.exists(within: 8))
        // The opening takes 2.4 s.
        sleep(3)
        var found = try audit(app, "Paywall")
        let buy = app.buttons["paywall.buyButton"]
        reveal(app, buy)
        assertInReach(app, buy, "Buy")
        for id in ["paywall.plan.annual", "paywall.plan.monthly"] {
            XCTAssertTrue(app.buttons[id].exists, id)
        }
        let restore = app.buttons["paywall.restore"]
        reveal(app, restore)
        assertInReach(app, restore, "Restore")
        found += try audit(app, "Paywall, scrolled")
        assertNone(found)
    }

    // MARK: - Settings

    func testSettings() throws {
        let app = CueApp.launch(seeded: true, contentSize: Self.ax3)
        let settings = app.cueTabBar.buttons["Settings"]
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        XCTAssertTrue(app.element("settings.recording").exists(within: 8))
        var found = try audit(app, "Settings")
        for (id, name) in [("settings.recording", "Recording"), ("settings.personalize", "Personalize"), ("settings.notifications", "Notifications")] {
            let row = app.element(id)
            app.scroll(to: row)
            row.tap()
            sleep(1)
            found += try audit(app, "Settings › \(name)")
            app.navigationBars.buttons.firstMatch.tap()
            // The list's rows are made as they come into view: the one just left is on screen again.
            XCTAssertTrue(row.exists(within: 5), "Settings › \(name) didn't go back to the list")
        }
        assertNone(found)
    }

    // MARK: - The recorder

    /// The recorder (Selfie, with the demo camera) and Studio: Record (Play, in Studio) in reach, nothing clipped.
    func testTheRecorder() throws {
        let app = CueApp.launch(seeded: true, contentSize: Self.ax3, extraArguments: ["-uiTestDemoCamera"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        let shutter = app.buttons["prompter.recordButton"]
        XCTAssertTrue(shutter.exists(within: 10))
        sleep(2)
        assertInReach(app, shutter, "Record")
        var found = try audit(app, "Recorder")
        let studio = app.segmentedControls["prompter.mode"].buttons.element(boundBy: 1)
        if studio.exists(within: 3) {
            studio.tap()
            sleep(1)
            assertInReach(app, app.buttons["prompter.playButton"], "Play, Studio")
            found += try audit(app, "Recorder › Studio")
        }
        assertNone(found)
    }

    // MARK: - The first flight

    /// Every chapter of the first flight (there is no Skip, so it is a common task): the welcome and the script stand still and scroll, the
    /// others scroll, and each one's button is in reach.
    func testTheFirstFlight() throws {
        var found: [String] = []
        for (step, button) in [
            ("welcome", "onboarding.getStarted"), ("universe", "onboarding.continue"), ("voyage", "onboarding.continue"),
            ("script", "onboarding.useScript"), ("voice", "onboarding.continue"),
        ] {
            let app = launchFirstFlight(step: step, contentSize: Self.ax3)
            let action = app.buttons[button]
            XCTAssertTrue(action.exists(within: 15), "No \(button) on \(step)")
            sleep(2)
            reveal(app, action)
            assertInReach(app, action, "\(step) › \(button)")
            found += try audit(app, "First flight › \(step)")
            app.terminate()
        }
        assertNone(found)
    }

    /// The welcome at AX3 is the opening's end standing still: every word of it is there, and Get started takes the flight on.
    func testTheWelcomeStandsStillAndGoesOn() {
        let app = launchFirstFlight(step: nil, contentSize: Self.ax3)
        XCTAssertTrue(app.descendants(matching: .any)["onboarding.welcomeStill"].firstMatch.exists(within: 15), "No still welcome at AX3")
        XCTAssertTrue(app.staticTexts["A teleprompter made for your creative universe."].exists)
        XCTAssertTrue(app.staticTexts["A teleprompter that follows your voice, with captions and posting to all your networks."].exists)
        for word in ["FOLLOWS YOUR VOICE", "AUTO CAPTIONS", "✦ AI SCRIPTS"] {
            XCTAssertTrue(app.descendants(matching: .any)[word].firstMatch.exists, word)
        }
        app.buttons["onboarding.getStarted"].tap()
        XCTAssertTrue(app.buttons["onboarding.continue"].exists(within: 10), "Get started didn't open chapter 1")
    }

    // MARK: - The editor

    /// Quick edit: the editor, its panels (which grow to AX3 and scroll) and Done's question, each with its action in reach.
    func testTheEditorAndItsPanels() throws {
        let app = openEditor(contentSize: Self.ax3)
        var found = try audit(app, "Editor")
        for tool in ["adjustVideo", "captions", "filters"] {
            EditorApp.tapTool(app, tool)
            let apply = app.buttons["edit.panel.apply"]
            XCTAssertTrue(apply.exists(within: 5), "\(tool) opened no panel")
            sleep(1)
            assertInReach(app, apply, "\(tool) › ✓")
            found += try audit(app, "Editor › \(tool)")
            apply.tap()
            sleep(1)
        }
        let done = app.buttons["edit.doneButton"]
        assertInReach(app, done, "Done")
        done.tap()
        sleep(2)
        found += try audit(app, "Editor › Done")
        assertNone(found)
    }

    // MARK: - Long languages and right to left

    /// German (long words) at AX3: the welcome and the review.
    func testGermanAtTheThirdAccessibilitySize() throws {
        assertNone(try welcomeAndReview(in: "de"))
    }

    /// Arabic (right to left) at AX3: the welcome and the review.
    func testArabicAtTheThirdAccessibilitySize() throws {
        assertNone(try welcomeAndReview(in: "ar"))
    }

    private func welcomeAndReview(in language: String) throws -> [String] {
        var found: [String] = []
        let welcome = launchFirstFlight(step: nil, contentSize: Self.ax3, appLanguage: language)
        XCTAssertTrue(welcome.buttons["onboarding.getStarted"].exists(within: 15))
        sleep(1)
        assertInReach(welcome, welcome.buttons["onboarding.getStarted"], "\(language) › Get started")
        found += try audit(welcome, "\(language) › Welcome")
        welcome.terminate()
        let app = CueApp.launch(seeded: true, sampleVideo: true, appLanguage: language, contentSize: Self.ax3)
        XCTAssertTrue(app.cueTabBar.exists(within: 15))
        app.cueTabs.element(boundBy: 1).tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.'")).firstMatch
        XCTAssertTrue(row.exists(within: 8))
        row.tap()
        let controls = app.descendants(matching: .any)["review.controls"].firstMatch
        XCTAssertTrue(controls.exists(within: 8))
        sleep(1)
        found += try audit(app, "\(language) › Review")
        let share = app.buttons["review.shareButton"]
        reveal(app, share, in: controls)
        assertInReach(app, share, "\(language) › Share")
        return found
    }

    // MARK: - 200%

    /// A line at AX3 is at least twice as tall as at the default size: a script's title on Scripts, a take's title on its review, an editor
    /// panel's subtitle, the paywall's eyebrow and the welcome's line under its title.
    func testTheTextAtLeastDoublesAtTheThirdAccessibilitySize() {
        let standard = textHeights(contentSize: Self.standard)
        let large = textHeights(contentSize: Self.ax3)
        XCTAssertEqual(Set(standard.keys), Set(large.keys), "Not every text was found at both sizes: \(standard) · \(large)")
        for (name, height) in standard {
            guard let grown = large[name], height > 0 else { continue }
            XCTAssertGreaterThanOrEqual(grown, height * 2, "\(name): \(height) pt at the default size, \(grown) pt at AX3 (×\(grown / height))")
        }
    }

    // MARK: - Helpers

    private func launchFirstFlight(step: String?, contentSize: String, appLanguage: String? = nil) -> XCUIApplication {
        var extra = ["-uiTestOnboarding", "-uiTestPermissions", "granted"]
        if let step, step != "welcome" { extra += ["-uiTestOnboardingStep", step] }
        return CueApp.launch(seeded: false, appLanguage: appLanguage, contentSize: contentSize, extraArguments: extra)
    }

    /// Takes › the "3 morning habits" take › Edit, the editor ready.
    private func openEditor(contentSize: String) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, sampleVideo: true, contentSize: contentSize)
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 15))
        takes.tap()
        XCTAssertTrue(app.takeRow().exists(within: 8))
        app.takeRow().tap()
        let edit = app.buttons["review.editButton"]
        XCTAssertTrue(edit.exists(within: 8))
        let controls = app.descendants(matching: .any)["review.controls"].firstMatch
        app.scroll(to: edit, in: controls.exists ? controls : nil)
        edit.tap()
        EditorApp.waitUntilReady(app)
        return app
    }

    /// The heights of the texts `testTheTextAtLeastDoublesAtTheThirdAccessibilitySize` compares, at one text size.
    private func textHeights(contentSize: String) -> [String: CGFloat] {
        var heights: [String: CGFloat] = [:]
        let app = CueApp.launch(seeded: true, sampleVideo: true, contentSize: contentSize)
        let row = app.staticTexts["Oat & Co. · sponsored read"]
        if row.exists(within: 20) { heights["Scripts › a script's title"] = row.frame.height }
        app.cueTabs["Takes"].tap()
        if app.takeRow().exists(within: 8) {
            app.takeRow().tap()
            let title = app.staticTexts["3 morning habits"].firstMatch
            if title.exists(within: 8) { heights["Review › the take's title"] = title.frame.height }
            let edit = app.buttons["review.editButton"]
            let controls = app.descendants(matching: .any)["review.controls"].firstMatch
            app.scroll(to: edit, in: controls.exists ? controls : nil)
            edit.tap()
            EditorApp.waitUntilReady(app)
            EditorApp.tapTool(app, "adjustVideo")
            let subtitle = app.staticTexts["edit.panel.subtitle"]
            if subtitle.exists(within: 5) { heights["Editor › a panel's subtitle"] = subtitle.frame.height }
        }
        app.terminate()
        let pro = CueApp.launch(seeded: true, contentSize: contentSize)
        pro.cueTabs["Profile"].tap()
        let upgrade = pro.buttons["profile.upgradeButton"]
        if upgrade.exists(within: 8) {
            pro.scroll(to: upgrade)
            upgrade.tap()
            sleep(3)
            let eyebrow = pro.staticTexts["CUE PRO"].firstMatch
            if eyebrow.exists(within: 3) { heights["Paywall › its eyebrow"] = eyebrow.frame.height }
        }
        pro.terminate()
        let flight = launchFirstFlight(step: nil, contentSize: contentSize)
        let line = flight.staticTexts["A teleprompter that follows your voice, with captions and posting to all your networks."]
        if line.exists(within: 15) {
            // The opening lands it at 6 s at the default size (the animations are sped up in tests); at AX3 it is there at once.
            sleep(2)
            heights["Welcome › the line under the title"] = line.frame.height
        }
        flight.terminate()
        return heights
    }

    /// `scroll(to:)`, then short held drags until the whole element is inside the window (a swipe can stop with it half past an edge).
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement, in container: XCUIElement? = nil) {
        app.scroll(to: element, in: container)
        let window = app.windows.firstMatch.frame
        let surface: XCUIElement = container.flatMap { $0.exists ? $0 : nil } ?? app
        for _ in 0..<4 where element.exists && !window.contains(element.frame) {
            let below = element.frame.maxY - window.maxY
            let distance = below > 0 ? -(below + 40) : window.minY - element.frame.minY + 40
            let start = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: min(200, max(-200, distance)))), withVelocity: .slow,
                thenHoldForDuration: 0.2
            )
            element.waitUntilStill()
        }
    }

    /// The element is on the screen, inside the window, and can be tapped.
    private func assertInReach(_ app: XCUIApplication, _ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists(within: 5), "\(name) isn't there", file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(name) can't be tapped at \(element.frame)", file: file, line: line)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(element.frame), "\(name) is at \(element.frame), outside the \(window.size) window", file: file, line: line)
    }

    /// The clipped text Xcode's audit finds on the screen (the system keyboard isn't the app's), with the screen's picture and hierarchy
    /// attached; the `dynamicType` rule's findings are attached too, as a report.
    /// Pulls the sheet on top up to its full height by its grabber, where nothing is scaled down.
    private func expandSheet(_ app: XCUIApplication) {
        let grabber = app.buttons["Sheet Grabber"].firstMatch
        guard grabber.exists(within: 3) else { return XCTFail("The sheet has no full height to go to") }
        guard grabber.value as? String != "Expanded" else { return }
        grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)))
        sleep(1)
        XCTAssertEqual(grabber.value as? String, "Expanded", "The sheet didn't go to full height")
    }

    /// The script page's bar title is a copy of the page's own (which wraps) that shows once that one has scrolled away: like the
    /// system's bar titles, it keeps one line and shows whole in the Large Content Viewer.
    private static let barCopies: Set<String> = ["page.barTitle"]

    /// Words the audit calls cut in two sheets at the standard text size too, where they show whole (measured 24/11/2026: the review's
    /// Export options and the header of Done's question): not a text size's doing. Every other word in those sheets is audited.
    private static let cutAtEverySize: [String: Set<String>] = [
        "Export options": ["Export options", "Burn in captions", "Quality"],
        "Editor › Done": ["EDIT SAVED · 1:02", "Is it ready to post?"],
    ]

    /// The title of Takes' Up next card ("Freestyle recording", two lines at AX3), which the audit calls cut on a 393 pt wide screen (iPhone
    /// 15 Pro and 16, the iPhone and the Simulator) and not on a 402 pt one (iPhone 17), where it has the same frame (152 × 77 pt) and font.
    /// Drawn whole on both (the pictures of Takes are attached), and still called cut at 393 pt with no line limit and its full height
    /// (measured 24/11/2026): nothing in its layout cuts it. Every other word on Takes is audited.
    private static let cutOnlyByTheAudit: Set<String> = ["takes.next.title"]

    private func audit(_ app: XCUIApplication, _ screen: String) throws -> [String] {
        var found: [String] = []
        let keyboard = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .null
        try app.performAccessibilityAudit(for: .textClipped) { issue in
            guard let element = issue.element, element.frame != .zero else { return true }
            if keyboard.contains(element.frame) || Self.barCopies.contains(element.identifier) { return true }
            if Self.cutOnlyByTheAudit.contains(element.identifier) { return true }
            if Self.cutAtEverySize[screen]?.contains(element.label) == true { return true }
            found.append("[\(screen)] \(issue.compactDescription) · id=\(element.identifier) · label=\(element.label) · \(element.frame)")
            return true
        }
        var report: [String] = []
        try app.performAccessibilityAudit(for: .dynamicType) { issue in
            report.append("\(issue.compactDescription) · id=\(issue.element?.identifier ?? "") · label=\(issue.element?.label ?? "")")
            return true
        }
        attach(app, screen, dynamicType: report)
        return found
    }

    private func attach(_ app: XCUIApplication, _ screen: String, dynamicType: [String]) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = "ax3-\(screen)"
        picture.lifetime = .keepAlways
        add(picture)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "ax3-\(screen)-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        guard !dynamicType.isEmpty else { return }
        let report = XCTAttachment(string: dynamicType.joined(separator: "\n"))
        report.name = "ax3-\(screen)-dynamicType"
        report.lifetime = .keepAlways
        add(report)
        print("DYNAMIC TYPE [\(screen)] \(dynamicType.count): \(dynamicType.prefix(8).joined(separator: " | "))")
    }

    private func assertNone(_ found: [String], file: StaticString = #filePath, line: UInt = #line) {
        for entry in found { print("CLIPPED \(entry)") }
        XCTAssertTrue(found.isEmpty, found.joined(separator: "\n"), file: file, line: line)
    }
}
