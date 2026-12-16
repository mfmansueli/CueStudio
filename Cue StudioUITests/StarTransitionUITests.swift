//
//  StarTransitionUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The idea's star is the transition into its script (09 §8): it covers the screen at least three seconds while the AI writes, with Cancel;
/// the script opens under it, or Cancel brings Scripts back with the idea still in the field. `-uiTestStarTransition` keeps the real timings
/// (UI tests shorten them otherwise).
@MainActor
final class StarTransitionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A typed idea is sent with the keyboard up: it goes down as the star rises, and the page opened under the star doesn't bring it back
    /// on its empty title (the AI writes it).
    func testTheKeyboardIsAwayWhileTheStarFliesAndWhenThePageOpens() {
        let app = launch()
        let field = app.descendants(matching: .any)["ideaCard.field"].firstMatch
        XCTAssertTrue(field.exists(within: 15))
        field.tap()
        field.typeText("3 tips for better lighting")
        XCTAssertTrue(app.keyboards.firstMatch.exists(within: 5))
        app.buttons["ideaCard.submit"].tap()
        let cancel = app.buttons["transition.cancel"]
        XCTAssertTrue(cancel.exists(within: 5), "No transition")
        let gone = NSPredicate(format: "exists == false")
        XCTAssertTrue(app.keyboards.firstMatch.matches(gone, within: 2))
        XCTAssertTrue(cancel.exists, "the keyboard went down while the star was still up")
        XCTAssertTrue(app.pageBackButton.exists(within: 15), "The script never opened")
        XCTAssertTrue(cancel.matches(gone, within: 10))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the page took the keyboard")
    }

    /// Once the star has landed the page writes, and it is already the page it will be (4.1): the same title, meter and state strip, the
    /// words where they will stay. Nothing moves when the writing ends. While the words come, nothing sits at the page's foot (no pill over
    /// them, no Record: owner, 05/11/2026); Record rises once they have settled.
    func testTheWordsArriveWhereTheyWillStay() throws {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestSlowWriting"])
        let send = app.buttons["ideaCard.submit"]
        XCTAssertTrue(send.exists(within: 15))
        send.tap()
        let writing = app.descendants(matching: .any)["page.writingText"].firstMatch
        XCTAssertTrue(writing.exists(within: 10), "The page never started writing")
        XCTAssertTrue(app.buttons["transition.cancel"].matches(NSPredicate(format: "exists == false"), within: 10))
        waitUntilSettled(writing)
        let writingFrame = writing.frame
        XCTAssertFalse(app.descendants(matching: .any)["page.writingPill"].firstMatch.exists, "A pill over the arriving words")
        XCTAssertFalse(app.buttons["detail.recordButton"].exists, "Record before the words have arrived")
        try capture(app, "page_writing")
        let editor = app.descendants(matching: .any)["page.editor"].firstMatch
        XCTAssertTrue(editor.exists(within: 15), "The writing never ended")
        XCTAssertTrue(app.buttons["detail.recordButton"].exists(within: 5), "Record never came once the words were there")
        waitUntilSettled(editor)
        try capture(app, "page_written")
        // The editor's frame holds its text view's insets (8 pt above, 5 pt at the side); the arriving words' frame is the words.
        XCTAssertEqual(editor.frame.minY + 8, writingFrame.minY, accuracy: 1, "the words moved when the writing ended")
        XCTAssertEqual(editor.frame.minX + 5, writingFrame.minX, accuracy: 1)
    }

    /// While the AI writes, the star says how much of the script is written ("42%", an estimate), the number only goes up, and it is never 100%
    /// before the script is there. The stub writer stalls: six words every 0.4 s and no end, until Cancel.
    func testTheStarSaysHowMuchIsWrittenAndTheNumberOnlyGoesUp() throws {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestStarTransition", "-uiTestWriterStalls"])
        let send = app.buttons["ideaCard.submit"]
        XCTAssertTrue(send.exists(within: 15))
        send.tap()
        let progress = app.descendants(matching: .any)["transition.progress"].firstMatch
        XCTAssertTrue(progress.exists(within: 5), "No percentage under the star")
        let first = percent(progress)
        XCTAssertGreaterThanOrEqual(first, 0, "not a percentage: \(String(describing: progress.value))")
        Thread.sleep(forTimeInterval: 2)
        let later = percent(progress)
        XCTAssertGreaterThan(later, first, "the words came in and the number stayed")
        XCTAssertLessThan(later, 100, "100% only once the script is there")
        try capture(app, "transition_progress")
        app.buttons["transition.cancel"].tap()
        XCTAssertTrue(progress.matches(NSPredicate(format: "exists == false"), within: 10))
    }

    /// Cancel brings Scripts back still: the dock and the tab bar come back once and stay, they don't bounce up and down (the owner saw
    /// them jump after a Cancel, 20/10/2026).
    func testAfterCancelTheDockAndTheTabBarStayStill() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestStarTransition", "-uiTestWriterStalls"])
        let send = app.buttons["ideaCard.submit"]
        XCTAssertTrue(send.exists(within: 15))
        send.tap()
        let cancel = app.buttons["transition.cancel"]
        XCTAssertTrue(cancel.exists(within: 10), "No transition")
        Thread.sleep(forTimeInterval: 1.5)
        cancel.tap()
        let dock = app.descendants(matching: .any)["scripts.promptCard"].firstMatch
        let tabs = app.cueTabBar
        var samples: [(dock: CGFloat, tabs: CGFloat)] = []
        for _ in 0..<40 {
            samples.append((dock.exists ? dock.frame.minY : -1, tabs.exists ? tabs.frame.minY : -1))
            Thread.sleep(forTimeInterval: 0.1)
        }
        let trace = samples.map { "\(Int($0.dock))/\(Int($0.tabs))" }.joined(separator: " ")
        print("CANCEL TRACE dock/tabs minY: \(trace)")
        // They come back in one movement (at most one way, then still): never up, then down, then up.
        XCTAssertLessThanOrEqual(Self.turns(samples.map(\.dock)), 1, "The dock bounced after Cancel: \(trace)")
        XCTAssertLessThanOrEqual(Self.turns(samples.map(\.tabs)), 1, "The tab bar bounced after Cancel: \(trace)")
        let settled = samples.dropFirst(12)
        XCTAssertEqual(Set(settled.map(\.dock)).count, 1, "The dock kept moving after Cancel: \(trace)")
        XCTAssertEqual(Set(settled.map(\.tabs)).count, 1, "The tab bar kept moving after Cancel: \(trace)")
    }

    // MARK: - Helpers

    /// A notification opened while the star waits for its script waits for the star (QA 15/12/2026: Your universe's introduction took the
    /// page from under the star, whose writing stopped, and the star stayed "drafting" over nothing until Cancel): the words keep coming, and
    /// once the star has left, the introduction comes.
    func testANotificationOpenedUnderTheStarWaitsForIt() {
        let app = CueApp.launch(seeded: true, extraArguments: [
            "-uiTestStarTransition", "-uiTestWriterStalls", "-uiTestNotificationTap", "universe", "-uiTestNotificationTapUnderStar",
        ])
        let send = app.buttons["ideaCard.submit"]
        XCTAssertTrue(send.exists(within: 15))
        send.tap()
        let progress = app.descendants(matching: .any)["transition.progress"].firstMatch
        XCTAssertTrue(progress.exists(within: 5), "No percentage under the star")
        // The tap has come by now (as soon as the star waits).
        Thread.sleep(forTimeInterval: 3)
        let first = percent(progress)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertGreaterThan(percent(progress), first, "The page under the star stopped writing")
        XCTAssertFalse(app.element("featureIntro.sheet").exists, "The notification opened under the star")
        app.buttons["transition.cancel"].tap()
        XCTAssertTrue(app.element("featureIntro.sheet").exists(within: 15), "The notification never opened after the star")
    }

    private func launch() -> XCUIApplication {
        CueApp.launch(seeded: true, extraArguments: ["-uiTestStarTransition"])
    }

    /// Until `element` stops moving (two looks 0.2 s apart agree), at most `timeout` seconds: its frame is then the one it keeps.
    private func waitUntilSettled(_ element: XCUIElement, timeout: TimeInterval = 3) {
        var last = element.frame
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            Thread.sleep(forTimeInterval: 0.2)
            let now = element.frame
            if now == last { return }
            last = now
        }
    }

    private func capture(_ app: XCUIApplication, _ name: String) throws {
        try ScreenFolder.save(app, name)
    }

    /// The number in "42%"; -1 when the element says something else.
    private func percent(_ element: XCUIElement) -> Int {
        let digits = (element.value as? String ?? "").filter(\.isNumber)
        return Int(digits) ?? -1
    }

    /// How many times a series of positions changes direction (a move up then down is one turn).
    private static func turns(_ values: [CGFloat]) -> Int {
        let steps = zip(values, values.dropFirst()).map { $1 - $0 }.filter { abs($0) > 0.5 }
        return zip(steps, steps.dropFirst()).filter { ($0 > 0) != ($1 > 0) }.count
    }
}
