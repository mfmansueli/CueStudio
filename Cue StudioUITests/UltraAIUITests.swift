//
//  UltraAIUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Ultra AI on the Scripts screen and in Find inspiration, with the stub client (`-uiTestUltra`): picking it asks first, saying no keeps
/// Apple Intelligence, the star and the page say "Ultra AI", the written script carries its fact-check reminder, and a failed polish is told
/// without the draft becoming the script.
@MainActor
final class UltraAIUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Picking Ultra AI shows the disclosure first; allowing it puts the chip on Ultra AI, and the idea is drafted under a star that says so,
    /// into a page whose fact-check reminder names Ultra AI.
    func testTheDocksUltraAsksFirstThenWritesTheScript() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestStarTransition"])
        pickUltra(app)
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5), "Ultra AI was picked without asking")
        XCTAssertTrue(text(app, containing: "Anthropic").exists, "The disclosure doesn’t say who processes the request")
        let allow = app.buttons["ultra.consent.allow"]
        app.scroll(to: allow)
        allow.tap()
        let chip = app.buttons["ideaCard.writerChip"]
        XCTAssertTrue(chip.exists(within: 5))
        XCTAssertTrue(chip.matches(NSPredicate(format: "label CONTAINS %@", "Ultra AI"), within: 5))
        let field = app.element("ideaCard.field")
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(text(app, containing: "Drafting with Ultra AI").exists(within: 5), "The star doesn't say Ultra AI")
        XCTAssertTrue(app.element("page.editor").exists(within: 20), "No page written by Ultra AI")
        XCTAssertTrue(text(app, containing: "Ultra AI can get facts wrong").exists(within: 5), "No Ultra AI fact-check reminder")
        // The words reach the editor as they are revealed: its value has them once the page has settled.
        let editor = app.element("page.editor")
        XCTAssertTrue(editor.matches(NSPredicate(format: "value CONTAINS %@", "Ultra polished opening"), within: 10))
        XCTAssertFalse(text(app, containing: "Gemini").exists, "The brand of the model is on screen")
    }

    /// On a script Ultra AI wrote, every touch-up is Apple Intelligence's (owner, 01/11/2026: Ultra writes, it never touches up): Improve says
    /// so, its Fit to time doesn't name Ultra AI, and fitting puts Apple Intelligence's answer on the page, not a second call to Ultra AI.
    func testEveryTouchUpOnAnUltraScriptIsAppleIntelligences() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed"])
        pickUltra(app)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        app.buttons["ideaCard.submit"].tap()
        let editor = app.element("page.editor")
        XCTAssertTrue(editor.exists(within: 20), "No page written by Ultra AI")
        XCTAssertTrue(editor.matches(NSPredicate(format: "value CONTAINS %@", "Ultra polished opening"), within: 10))
        let improve = app.buttons["page.improveButton"]
        XCTAssertTrue(improve.exists(within: 5), "No Improve on a script Ultra AI wrote")
        improve.tap()
        XCTAssertTrue(app.staticTexts["Apple Intelligence · Private Cloud Compute"].exists(within: 5), "Improve doesn't say Apple Intelligence does it")
        let fit = app.buttons["improve.tool.fitToTime"]
        XCTAssertTrue(fit.exists(within: 5), "Improve has no Fit to time")
        XCTAssertFalse(fit.label.contains("Ultra AI"), "Fit to time still names Ultra AI: \(fit.label)")
        fit.tap()
        XCTAssertTrue(editor.matches(NSPredicate(format: "value CONTAINS %@", "Rewritten with fitToTime"), within: 15))
        XCTAssertFalse(editor.matches(NSPredicate(format: "value CONTAINS %@", "Ultra fitted script"), within: 1))
    }

    /// A script Ultra AI wrote past the network's top whose own fit failed (`-uiTestUltraLong`): the length bar says so under its track and offers
    /// Apple Intelligence's "Fit to time"; Record's "A bit long" question makes it shorter the same way.
    func testTheLengthBarSaysAnUltraScriptIsPastTheIdealAndFitsIt() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraLong"])
        pickUltra(app)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        app.buttons["ideaCard.submit"].tap()
        let editor = app.element("page.editor")
        XCTAssertTrue(editor.exists(within: 20), "No page written by Ultra AI")
        XCTAssertTrue(editor.matches(NSPredicate(format: "value CONTAINS %@", "Ultra long paragraph"), within: 15))
        let past = app.element("page.lengthBar.past")
        XCTAssertTrue(past.exists(within: 5), "The length bar doesn't say the script is past the ideal")
        XCTAssertTrue(past.label.contains("TikTok"), "The line doesn't name the platform: \(past.label)")
        let fit = app.buttons["page.lengthBar.fit"]
        XCTAssertTrue(fit.exists && !fit.label.contains("Ultra AI"), "The bar's fit still names Ultra AI: \(fit.label)")
        // Record rises once the words have landed (the 0.7 s hand-over): tapped mid-rise, it isn't there yet.
        let record = app.buttons["detail.recordButton"]
        record.waitUntilStill()
        record.tap()
        let shorter = app.buttons["page.nudge.shorter"]
        XCTAssertTrue(shorter.exists(within: 5), "No \"A bit long\" question")
        XCTAssertFalse(shorter.label.contains("Ultra AI"), "The nudge's Make it shorter still names Ultra AI: \(shorter.label)")
        shorter.tap()
        XCTAssertTrue(editor.matches(NSPredicate(format: "value CONTAINS %@", "Rewritten with fitToTime"), within: 15))
        XCTAssertFalse(text(app, containing: "Gemini").exists, "The brand of the model is on screen")
    }

    /// Settings › Privacy & AI data › What Ultra AI sends: what goes to Anthropic, what never does, what Anthropic does with it, and the requests
    /// word for word (App Review 5.1.2(i)), the same facts the permission's card opens to.
    func testPrivacyHasEverythingUltraAISends() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed"])
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 10))
        settings.tap()
        let privacy = app.element("settings.privacy")
        app.scroll(to: privacy)
        privacy.tap()
        let detail = app.element("privacy.ultraDetail")
        app.scroll(to: detail)
        detail.tap()
        XCTAssertTrue(app.element("privacy.ultraDetail.screen").exists(within: 5))
        XCTAssertTrue(text(app, containing: "The draft between writing steps").exists, "The draft isn't listed as sent")
        // Fit to time on the page is Apple Intelligence's: nothing the creator edits goes back to Ultra AI.
        XCTAssertFalse(text(app, containing: "With Fit to time").exists, "Fit to time is listed as sent, but it never goes to Ultra AI")
        // Lower down the list, which only builds the rows on screen.
        let training = text(app, containing: "doesn’t use it to train")
        app.scroll(to: training)
        XCTAssertTrue(training.exists, "What Anthropic does with it is missing")
        XCTAssertTrue(text(app, containing: "up to 2 years").exists, "Anthropic's longer retention of a flagged request is missing")
        let requests = app.element("privacy.ultraRequests")
        app.scroll(to: requests)
        requests.tap()
        XCTAssertTrue(app.element("ultra.payload.draft").exists(within: 5), "The requests aren't shown word for word")
        XCTAssertFalse(text(app, containing: "Gemini").exists, "The brand of the model is on screen")
    }

    /// From the second use of the AI the dock invites to Ultra AI with its free scripts; "Try it" asks first (saying the first three are free),
    /// and allowing it puts the chip on Ultra AI and ends the invitation.
    func testTheInvitationAsksFirstThenPicksUltra() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraInvite"])
        XCTAssertTrue(app.element("ultra.invite").exists(within: 15), "No invitation on the dock after the AI was used")
        XCTAssertTrue(text(app, containing: "3 free scripts").exists, "The invitation doesn't say the scripts are free")
        app.buttons["ultra.invite.try"].tap()
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5), "Ultra AI was tried without asking")
        XCTAssertTrue(text(app, containing: "Your first 3 scripts are free.").exists, "The permission doesn't say what is free")
        let allow = app.buttons["ultra.consent.allow"]
        app.scroll(to: allow)
        allow.tap()
        let chip = app.buttons["ideaCard.writerChip"]
        XCTAssertTrue(chip.matches(NSPredicate(format: "label CONTAINS %@", "Ultra AI"), within: 5))
        XCTAssertTrue(app.element("ultra.invite").isGone(within: 5), "The invitation stayed once Ultra AI was allowed")
    }

    /// Closed on the dock, the invitation is gone from Find inspiration too: its "Draft with Ultra AI" no longer says the scripts are free.
    func testClosingTheInvitationClosesItEverywhere() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraInvite", "-uiTestTopics", "food"])
        XCTAssertTrue(app.element("ultra.invite").exists(within: 15))
        app.buttons["ultra.invite.close"].tap()
        XCTAssertTrue(app.element("ultra.invite").isGone(within: 5), "The invitation didn't close")
        app.buttons["ideaCard.inspirationButton"].tap()
        XCTAssertTrue(app.element("inspiration.card.title").exists(within: 10))
        let ultra = app.buttons["inspiration.writeUltra"]
        XCTAssertTrue(ultra.exists(within: 5))
        XCTAssertFalse(ultra.label.contains("free"), "Closed on the dock, the invitation is still in Find inspiration: \(ultra.label)")
    }

    /// In Find inspiration the invitation is no card above the idea (it pushed the idea under the actions): the sheet's own "Draft with
    /// Ultra AI" says "· 3 free", the idea stays whole above the actions, and the button asks first like every invitation.
    func testFindInspirationCarriesTheInvitationOnItsUltraButton() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraInvite", "-uiTestTopics", "food"])
        XCTAssertTrue(app.buttons["ideaCard.inspirationButton"].exists(within: 15))
        app.buttons["ideaCard.inspirationButton"].tap()
        let title = app.element("inspiration.card.title")
        XCTAssertTrue(title.exists(within: 10))
        // The dock's own line stays under the sheet; the sheet has no card of its own.
        let sheet = app.element("inspiration.sheet")
        XCTAssertFalse(sheet.descendants(matching: .any)["ultra.invite"].exists, "The invitation's card is back in Find inspiration")
        let ultra = app.buttons["inspiration.writeUltra"]
        XCTAssertTrue(ultra.exists(within: 5))
        XCTAssertTrue(ultra.label.contains("3 free"), "The Ultra AI action doesn't say the first scripts are free: \(ultra.label)")
        // The idea ends above "Start with it", whatever the invitation.
        let card = app.element("inspiration.card")
        let use = app.buttons["inspiration.use"]
        XCTAssertTrue(card.exists)
        XCTAssertLessThanOrEqual(card.frame.maxY, use.frame.minY, "The idea runs under the actions")
        XCTAssertLessThanOrEqual(title.frame.maxY, use.frame.minY, "The idea's title is under the actions")
        ultra.tap()
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5), "Ultra AI was tried without asking")
    }

    /// With the free scripts used up, picking Ultra AI offers Cue Pro (its own calm Pro), and the chip stays on Apple
    /// Intelligence.
    func testWithNoFreeScriptsLeftUltraOffersCuePro() {
        let app = CueApp.launch(
            seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraScriptsLeft", "0"]
        )
        pickUltra(app)
        XCTAssertTrue(text(app, containing: "Keep writing with Ultra AI.").exists(within: 5), "No Cue Pro when the free scripts are used up")
        XCTAssertTrue(text(app, containing: "Cue Pro adds 30 a month.").exists, "The Pro doesn't say how many scripts Cue Pro brings")
        app.buttons["paywall.closeButton"].tap()
        let chip = app.buttons["ideaCard.writerChip"]
        XCTAssertTrue(chip.exists(within: 5))
        XCTAssertTrue(chip.label.contains("Apple Intelligence"), chip.label)
    }

    /// The last free Ultra AI script written, the dock's next idea sent with Ultra still picked: Cue Pro is offered and the idea stays on the card
    /// (QA hunt 23/11/2026: the card had already moved on to the next idea, and the one sent was counted as liked and lost).
    func testAnIdeaSentWithUltraUsedUpStaysOnTheCard() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraScriptsLeft", "1"])
        pickUltra(app)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(app.element("page.editor").exists(within: 20), "The last free Ultra AI script wasn't written")
        app.pageBackButton.tap()
        XCTAssertTrue(field.exists(within: 8))
        // The empty field reads the card's suggestion.
        XCTAssertTrue(field.matches(NSPredicate(format: "value.length > 0"), within: 15), "No idea on the card")
        let idea = field.value as? String ?? ""
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(text(app, containing: "Keep writing with Ultra AI.").exists(within: 5), "No Cue Pro when the free scripts are used up")
        app.buttons["paywall.closeButton"].tap()
        XCTAssertTrue(field.exists(within: 5))
        XCTAssertEqual(field.value as? String, idea, "The idea sent left the card although nothing was written")
    }

    /// Where Apple Intelligence can't draft (here it is turned off), Ultra AI picked sends the card's idea as on any iPhone: the card moves on
    /// to the next idea (QA 15/12/2026: the idea went without its angle and opening line, and stayed on the card, ready to be paid for twice).
    func testTheCardsIdeaSentWithUltraWhereAppleIntelligenceIsOffMovesOn() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestAIUnavailable", "off"])
        pickUltra(app)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.matches(NSPredicate(format: "value.length > 0"), within: 15), "No idea on the card")
        let idea = field.value as? String ?? ""
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(app.element("page.editor").exists(within: 20), "Ultra AI didn't write the card's idea")
        app.pageBackButton.tap()
        XCTAssertTrue(
            field.matches(NSPredicate(format: "value.length > 0 AND value != %@", idea), within: 15), "The idea sent is still on the card"
        )
    }

    /// The permission says what goes and to whom before Allow (App Review 5.1.1(i), 5.1.2(i)): the card names Anthropic and what never goes,
    /// above the buttons without scrolling; "See everything sent" opens the whole detail in the card and "Hide details" closes it; the privacy
    /// policy opens in Safari; and the button says it is a permission.
    func testThePermissionSaysWhatIsSentBeforeAllow() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra"])
        pickUltra(app)
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5), "Ultra AI was picked without asking")
        let disclosure = app.element("ultra.consent.disclosure")
        let never = app.element("ultra.consent.neverSent")
        let allow = app.buttons["ultra.consent.allow"]
        XCTAssertTrue(disclosure.exists(within: 5), "The permission doesn't say what is sent")
        XCTAssertTrue(disclosure.label.contains("Anthropic"), disclosure.label)
        XCTAssertTrue(never.label.contains("30 days"), never.label)
        XCTAssertEqual(allow.label, "Allow and try free")
        // The summary is on screen, above the buttons, without scrolling.
        XCTAssertTrue(never.isHittable, "The summary is under the fold")
        XCTAssertLessThanOrEqual(never.frame.maxY, allow.frame.minY, "The summary is behind the buttons")
        let toggle = app.buttons["ultra.consent.detailsToggle"]
        XCTAssertTrue(toggle.exists)
        XCTAssertEqual(toggle.value as? String, "Collapsed")
        XCTAssertFalse(app.element("ultra.consent.details").exists, "The details are open before they were asked for")
        toggle.tap()
        let details = app.element("ultra.consent.details")
        XCTAssertTrue(details.exists(within: 5), "See everything sent opened nothing")
        XCTAssertTrue(toggle.matches(NSPredicate(format: "value == 'Expanded'"), within: 5))
        XCTAssertTrue(toggle.label.contains("Hide details"), toggle.label)
        for line in ["Your name or username.", "Anthropic, PBC", "Up to 3 requests per script"] {
            let shown = text(app, containing: line)
            app.scroll(to: shown)
            XCTAssertTrue(shown.exists, "The details don't say “\(line)”")
        }
        app.scroll(to: toggle)
        toggle.tap()
        XCTAssertTrue(details.waitForNonExistence(timeout: 5), "Hide details left them open")
        XCTAssertTrue(toggle.label.contains("See everything sent"), toggle.label)
        let policy = app.links["ultra.consent.privacyPolicy"]
        app.scroll(to: policy)
        XCTAssertTrue(policy.exists, "No privacy policy on the permission")
        policy.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 10), "The privacy policy didn't open")
        app.activate()
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5), "The permission closed while the policy was open")
    }

    /// "Keep Apple Intelligence" on the disclosure: nothing is allowed, and the chip stays on Apple Intelligence.
    func testSayingNoKeepsAppleIntelligence() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra"])
        pickUltra(app)
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5))
        let decline = app.buttons["ultra.consent.decline"]
        app.scroll(to: decline)
        decline.tap()
        let chip = app.buttons["ideaCard.writerChip"]
        XCTAssertTrue(chip.exists(within: 5))
        XCTAssertTrue(chip.label.contains("Apple Intelligence"), chip.label)
    }

    /// "Delete my Cue data" takes Ultra AI's permission back (owner, 09/11/2026): the confirmation says what already left can't be called back,
    /// the switch is off afterwards, and picking Ultra AI again asks first.
    func testDeletingMyDataAsksForUltraAgain() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed"])
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let privacy = app.element("settings.privacy")
        app.scroll(to: privacy)
        privacy.tap()
        let ultraSwitch = app.switches["privacy.ultra"]
        XCTAssertTrue(ultraSwitch.exists(within: 5))
        XCTAssertEqual(ultraSwitch.value as? String, "1")
        let delete = app.element("settings.deleteData")
        app.scroll(to: delete)
        delete.tap()
        XCTAssertTrue(app.element("actionSheet.note").exists(within: 5), "The confirmation doesn't say what can't be called back")
        XCTAssertTrue(text(app, containing: "within 30 days").exists && text(app, containing: "up to 2 years").exists)
        app.buttons["privacy.confirmDelete"].firstMatch.tap()
        app.scroll(to: ultraSwitch)
        XCTAssertTrue(ultraSwitch.matches(NSPredicate(format: "value == '0'"), within: 5), "Ultra AI is still allowed after deleting the data")
        app.cueTabs["Scripts"].tap()
        pickUltra(app)
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5), "Ultra AI was picked without asking again")
    }

    /// Find inspiration's "Draft with Ultra AI": the card's idea is written by Ultra AI, and the dock's own draft is untouched.
    func testFindInspirationDraftsWithUltra() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestTopics", "food"])
        XCTAssertTrue(app.buttons["ideaCard.inspirationButton"].exists(within: 15))
        app.buttons["ideaCard.inspirationButton"].tap()
        let ultra = app.buttons["inspiration.writeUltra"]
        XCTAssertTrue(ultra.exists(within: 5), "No Ultra AI button where Ultra AI is offered")
        XCTAssertTrue(app.element("inspiration.card.title").exists(within: 10))
        ultra.tap()
        XCTAssertTrue(app.element("page.editor").exists(within: 20), "No page written from the idea")
        XCTAssertTrue(text(app, containing: "Ultra AI can get facts wrong").exists(within: 5))
    }

    /// The polish fails: a toast says so, and no page opens with the unfinished draft.
    func testAFailedPolishIsToldAndTheDraftIsNeverTheScript() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraReviewFails"])
        pickUltra(app)
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(EditorApp.toastSays(app, "couldn’t polish", timeout: 15), "The failure wasn't told")
        XCTAssertFalse(text(app, containing: "Ultra draft paragraph").exists, "The unfinished draft was shown as the script")
    }

    /// Cue left while Ultra AI writes and, back in it, its connection is found dead, as iOS leaves one it took from a suspended app (QA
    /// 15/12/2026: the creator came back online to "Ultra AI needs the internet", with nothing to tap): the toast doesn't blame the internet
    /// and carries Try again, the idea is still in the field, and nothing is sent again until Try again is tapped. iOS never suspends an app
    /// under a UI test (waited two minutes, 16/12/2026), so the test's server cuts the connection as Cue comes back.
    func testComingBackToAScriptIOSCutOffOffersTryAgainAndDoesntBlameTheInternet() throws {
        let server = try LocalUltraServer()
        defer { server.stop() }
        let port = try XCTUnwrap(server.start(), "The test's server didn't start")
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraServer", String(port)])
        pickUltra(app)
        let field = app.element("ideaCard.field")
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        let idea = try XCTUnwrap(field.value as? String)
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(app.buttons["transition.cancel"].exists(within: 10), "No star")
        let asked = expectation(for: NSPredicate { _, _ in server.calls == 1 }, evaluatedWith: nil)
        wait(for: [asked], timeout: 15)

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 15), "Cue never left the screen")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "Cue never came back")
        server.cut()

        let told = app.descendants(matching: .any).matching(identifier: "toast")
            .matching(NSPredicate(format: "label CONTAINS %@", "Ultra AI")).firstMatch
        XCTAssertTrue(told.exists(within: 15), "The creator wasn't told")
        XCTAssertFalse(told.label.contains("internet"), "Said “\(told.label)” to a creator who is online")
        XCTAssertEqual(server.calls, 1, "Sent again without being asked")
        app.buttons["toast.action"].tap()
        let again = expectation(for: NSPredicate { _, _ in server.calls == 2 }, evaluatedWith: nil)
        wait(for: [again], timeout: 15)
        app.buttons["transition.cancel"].tap()
        XCTAssertTrue(field.exists(within: 10))
        XCTAssertEqual(field.value as? String, idea, "The idea left the field")
    }

    /// The scripts left that Cue shows are Cue's server's from the moment Cue opens, and again each time it comes back to the front: not this
    /// iPhone's own count until a script is written in this launch (owner, 17/12/2026: a second iPhone on the same Apple Account showed its own
    /// count, blind to the scripts written on the other one).
    func testTheScriptsLeftAreTheServersFromLaunchAndBackInFront() throws {
        func enforced(left: Int) -> String {
            #"{"metering":"enforce","paused":false,"membership":"free","freeLeft":\#(left),"monthLeft":0,"left":\#(left),"freeTotal":3,"monthTotal":0}"#
        }
        let server = try LocalUltraServer()
        defer { server.stop() }
        server.allowance = enforced(left: 1)
        let port = try XCTUnwrap(server.start(), "The test's server didn't start")
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraServer", String(port)])
        let profile = app.cueTabs["Profile"]
        XCTAssertTrue(profile.exists(within: 15))
        profile.tap()
        XCTAssertTrue(text(app, containing: "1 OF 3 FREE LEFT").exists(within: 10), "The Profile showed this iPhone's count, not the server's")

        server.allowance = enforced(left: 0)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 15), "Cue never left the screen")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "Cue never came back")
        XCTAssertTrue(text(app, containing: "0 OF 3 FREE LEFT").exists(within: 10), "Back in front, the count wasn't asked again")
        XCTAssertEqual(server.calls, 0, "Asking the count wrote a script")
    }

    /// On Pro the Profile says the month's scripts and the free ones still unused apart (owner, 17/12/2026: one number for both read as the
    /// month's 30 not moving while the free ones went first).
    func testProSaysTheMonthAndTheFreeOnesApart() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestPro", "-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraScriptsLeft", "1"])
        let profile = app.cueTabs["Profile"]
        XCTAssertTrue(profile.exists(within: 15))
        profile.tap()
        XCTAssertTrue(text(app, containing: "30 LEFT THIS MONTH · 1 FREE").exists(within: 10), "The month and the free ones weren't said apart")
    }

    // MARK: - Pictures for the contrast audit

    /// The pictures and hierarchies `tools/contrast/audit.py` measures (`TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`): the dock's chip on Ultra AI,
    /// the permission sheet, the star, the written page with its reminder, Find inspiration's button and Settings.
    func testCaptureUltraAIScreensForTheContrastAudit() throws {
        guard let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func shot(_ app: XCUIApplication, _ name: String) throws {
            sleep(1)
            try app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
            try app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        }
        var app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestStarTransition", "-uiTestUltraSlow", "-uiTestTopics", "food"])
        pickUltra(app)
        XCTAssertTrue(app.element("ultra.consent").exists(within: 5))
        try shot(app, "ultra_01_consent")
        app.buttons["ultra.consent.detailsToggle"].tap()
        XCTAssertTrue(app.element("ultra.consent.details").exists(within: 5))
        try shot(app, "ultra_02_consent-open")
        app.buttons["ultra.consent.allow"].tap()
        try shot(app, "ultra_04_dock-chip")
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(text(app, containing: "Drafting with Ultra AI").exists(within: 5))
        try shot(app, "ultra_05_star")
        XCTAssertTrue(app.element("page.editor").exists(within: 30))
        try shot(app, "ultra_06_page")
        app.pageBackButton.tap()
        app.buttons["ideaCard.inspirationButton"].tap()
        XCTAssertTrue(app.buttons["inspiration.writeUltra"].exists(within: 5))
        XCTAssertTrue(app.element("inspiration.card.title").exists(within: 10))
        try shot(app, "ultra_07_inspiration")
        // Settings from a fresh launch: the sheet's own scroll can take a swipe meant to close it.
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed"])
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 10))
        settings.tap()
        let privacy = app.element("settings.privacy")
        app.scroll(to: privacy)
        privacy.tap()
        XCTAssertTrue(app.element("privacy.ultra").exists(within: 5))
        try shot(app, "ultra_08_settings-privacy")
    }

    /// Settings › Privacy › Ultra AI · Lab opens on its counts, and gives the free scripts back (it was a black screen until 29/10/2026: the
    /// lab was made when an empty view appeared, which never happens).
    func testTheLabOpensAndGivesTheFreeScriptsBack() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraScriptsLeft", "0"])
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 10))
        settings.tap()
        let privacy = app.element("settings.privacy")
        app.scroll(to: privacy)
        privacy.tap()
        let lab = app.element("privacy.ultraLab")
        app.scroll(to: lab)
        lab.tap()
        let giveBack = app.element("ultraLab.resetAllowance")
        app.scroll(to: giveBack)
        XCTAssertTrue(app.staticTexts["Ultra AI · 0 of 3 free left"].exists(within: 5))
        giveBack.tap()
        XCTAssertTrue(app.staticTexts["Ultra AI · 3 of 3 free left"].exists(within: 5))
    }

    /// The lab says what a script cost (its two calls, in the usage each step reported) and adds it to what this iPhone spent. With
    /// `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>` it keeps the pictures for `tools/contrast/audit.py`.
    func testTheLabSaysWhatAScriptCost() throws {
        let folder = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        func shot(_ app: XCUIApplication, _ name: String) throws {
            guard let folder else { return }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            sleep(1)
            try app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
            try app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        }
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed"])
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 10))
        settings.tap()
        let privacy = app.element("settings.privacy")
        app.scroll(to: privacy)
        privacy.tap()
        let lab = app.element("privacy.ultraLab")
        app.scroll(to: lab)
        lab.tap()
        let total = app.element("ultraLab.spend.total")
        XCTAssertTrue(total.exists(within: 5))
        XCTAssertTrue(total.label.contains("0 calls"), "Nothing was spent yet: \(total.label)")
        try shot(app, "ultra_cost_01_lab")
        let prompt = app.element("ultraLab.prompt")
        app.scroll(to: prompt)
        prompt.tap()
        prompt.typeText("Why I stopped buying bottled water")
        // A drag above the keyboard closes it (the lab's list does on a scroll); the scroll's own drag starts where the keyboard is.
        if app.keyboards.firstMatch.exists { app.swipeDown() }
        let generate = app.buttons["ultraLab.generate"]
        app.scroll(to: generate)
        generate.tap()
        // The result is lower down the list, which only builds the rows on screen.
        let runCost = app.element("ultraLab.runCost")
        app.scroll(to: runCost)
        XCTAssertFalse(app.element("ultraLab.failure").exists, "The lab's script failed")
        XCTAssertTrue(runCost.label.contains("2 calls"), "The script's cost: \(runCost.label)")
        try shot(app, "ultra_cost_02_run")
        for _ in 0..<12 where !total.isHittable { app.swipeDown() }
        XCTAssertTrue(total.label.contains("2 calls"), "This iPhone's total: \(total.label)")
        XCTAssertTrue(app.element("ultraLab.spend.scripts").exists, "What a finished script costs is missing")
        try shot(app, "ultra_cost_03_total")
    }

    /// The pictures of the length bar past the ideal, Improve's header, the "A bit long" question and What Ultra AI
    /// sends, for `tools/contrast/audit.py` (`TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`).
    func testCaptureUltraFitAndPrivacyForTheContrastAudit() throws {
        guard let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func shot(_ app: XCUIApplication, _ name: String) throws {
            sleep(1)
            try app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
            try app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        }
        var app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraLong"])
        pickUltra(app)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(app.element("page.lengthBar.past").exists(within: 25))
        try shot(app, "ultra_fit_01_length-bar")
        app.buttons["page.improveButton"].tap()
        XCTAssertTrue(app.buttons["improve.tool.fitToTime"].exists(within: 5))
        try shot(app, "ultra_fit_02_improve")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["detail.recordButton"].exists(within: 5))
        app.buttons["detail.recordButton"].tap()
        XCTAssertTrue(app.buttons["page.nudge.shorter"].exists(within: 5))
        try shot(app, "ultra_fit_03_nudge")
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed"])
        let settings = app.cueTabs["Settings"]
        XCTAssertTrue(settings.exists(within: 10))
        settings.tap()
        let privacy = app.element("settings.privacy")
        app.scroll(to: privacy)
        privacy.tap()
        let detail = app.element("privacy.ultraDetail")
        app.scroll(to: detail)
        try shot(app, "ultra_fit_04_privacy")
        detail.tap()
        XCTAssertTrue(app.element("privacy.ultraDetail.screen").exists(within: 5))
        try shot(app, "ultra_fit_05_sends-top")
        let training = text(app, containing: "doesn’t use it to train")
        app.scroll(to: training)
        try shot(app, "ultra_fit_06_sends-middle")
        let requests = app.element("privacy.ultraRequests")
        app.scroll(to: requests)
        try shot(app, "ultra_fit_07_sends-bottom")
        requests.tap()
        XCTAssertTrue(app.element("ultra.payload.draft").exists(within: 5))
        try shot(app, "ultra_fit_08_requests")
    }

    /// Ultra AI's scene round the star, in pictures through a whole run (`TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`): the stub paced as Gemini's
    /// go with a long check (`-uiTestUltraPacedLong`: 22 s of thinking with no words, when the galaxy must keep turning, and a comet), real
    /// animations, a picture every 1.2 s until the page is there; the words under the scene for `tools/contrast/audit.py`.
    func testCaptureTheUltraWaitScene() throws {
        guard let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = CueApp.launch(
            seeded: true, animations: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestStarTransition", "-uiTestUltraPacedLong"]
        )
        pickUltra(app)
        let field = app.element("ideaCard.field")
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("Why I stopped buying bottled water")
        app.buttons["ideaCard.submit"].tap()
        XCTAssertTrue(text(app, containing: "Drafting with Ultra AI").exists(within: 5))
        try app.debugDescription.write(to: folder.appending(path: "ultra_wait.txt"), atomically: true, encoding: .utf8)
        let started = Date()
        var shot = 0
        while Date().timeIntervalSince(started) < 60, !app.element("page.editor").exists {
            try app.screenshot().pngRepresentation.write(to: folder.appending(path: String(format: "ultra_wait_%02d.png", shot)))
            shot += 1
            Thread.sleep(forTimeInterval: 1.2)
        }
        XCTAssertTrue(app.element("page.editor").exists(within: 10), "No page after the scene")
    }

    /// The invitation and what follows the free scripts, for the same audit: the dock's line, Find inspiration's card, the Profile's plan card
    /// with Ultra AI's line, My Cue Voice's card, the regular Pro with Ultra AI's line, and the calm Pro once the free scripts are used up.
    func testCaptureUltraAIInvitationForTheContrastAudit() throws {
        guard let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_FIDELITY_DIR to capture") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func shot(_ app: XCUIApplication, _ name: String) throws {
            sleep(1)
            try app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
            try app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        }
        var app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraInvite", "-uiTestTopics", "food"])
        XCTAssertTrue(app.element("ultra.invite").exists(within: 15))
        try shot(app, "ultra_09_dock-invite")
        app.buttons["ideaCard.inspirationButton"].tap()
        XCTAssertTrue(app.element("inspiration.card.title").exists(within: 10))
        XCTAssertTrue(app.buttons["inspiration.writeUltra"].matches(NSPredicate(format: "label CONTAINS %@", "3 free"), within: 5))
        try shot(app, "ultra_10_inspiration-invite")
        app.swipeDown(velocity: .fast)
        let profile = app.cueTabs["Profile"]
        XCTAssertTrue(profile.exists(within: 10))
        profile.tap()
        XCTAssertTrue(app.element("profile.ultraAllowance").exists(within: 5))
        try shot(app, "ultra_11_profile-plan")
        let edit = app.buttons["profile.editVoice"]
        if edit.exists(within: 3) {
            app.scroll(to: edit)
            edit.tap()
            XCTAssertTrue(app.element("voicePage").exists(within: 5))
            let card = app.element("ultra.invite")
            app.scroll(to: card)
            try shot(app, "ultra_12_voice-invite")
            app.navigationBars.buttons.firstMatch.tap()
        }
        let upgrade = app.buttons["profile.upgradeButton"]
        app.scroll(to: upgrade)
        upgrade.tap()
        XCTAssertTrue(text(app, containing: "Ultra AI scripts a month").exists(within: 8))
        try shot(app, "ultra_13_pro-benefits")
        app.terminate()
        app = CueApp.launch(seeded: true, extraArguments: ["-uiTestUltra", "-uiTestUltraAllowed", "-uiTestUltraScriptsLeft", "0"])
        pickUltra(app)
        XCTAssertTrue(text(app, containing: "Keep writing with Ultra AI.").exists(within: 5))
        try shot(app, "ultra_14_pro-ultra")
    }

    // MARK: - Helpers

    private func text(_ app: XCUIApplication, containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func pickUltra(_ app: XCUIApplication) {
        let chip = app.buttons["ideaCard.writerChip"]
        XCTAssertTrue(chip.exists(within: 15), "No writer chip where Ultra AI is offered")
        chip.tap()
        // "Ultra AI · 3 of 3 free left": the menu says how many are left.
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ultra AI")).firstMatch
        XCTAssertTrue(option.exists(within: 5), "The writer menu has no Ultra AI")
        option.tap()
    }
}
