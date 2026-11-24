//
//  IPadKeyboardUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A hardware keyboard on the iPad: the menu bar's New script (⌘N) and tabs (⌘1…), a sheet's way out (⌘.; Esc runs the same action, but
/// the Simulator hands Esc to the app only now and then) and not on one holding typed words, and Space, ← and → on a take's review.
@MainActor
final class IPadKeyboardUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("A hardware keyboard on the iPad") }
    }

    func testCommandNOpensNewScriptAndCommandPeriodClosesIt() {
        let app = CueApp.launch(seeded: true)
        XCTAssertTrue(app.element("ideaCard.field").exists(within: 15))
        app.typeKey("n", modifierFlags: .command)
        let write = app.buttons["newScript.write"]
        XCTAssertTrue(write.exists(within: 5), "⌘N opens New script")
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(write.waitForNonExistence(timeout: 5), "⌘. closes it")
    }

    func testCommandPeriodKeepsASheetHoldingTypedWords() {
        let app = CueApp.launch(seeded: true)
        XCTAssertTrue(app.element("ideaCard.field").exists(within: 15))
        app.typeKey("n", modifierFlags: .command)
        let importButton = app.buttons["newScript.import"]
        XCTAssertTrue(importButton.exists(within: 5))
        importButton.tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.exists(within: 5), "Import's text box")
        editor.tap()
        editor.typeText("A script I typed")
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(app.buttons["import.use"].exists(within: 2), "The way out keeps the typed words")
        XCTAssertEqual(editor.value as? String, "A script I typed")
    }

    func testCommandDigitsSelectTheTabs() {
        let app = CueApp.launch(seeded: true)
        XCTAssertTrue(app.element("ideaCard.field").exists(within: 15))
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(tab(app, "Takes").wait(for: \.isSelected, toEqual: true, timeout: 5), "⌘2 is Takes")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(tab(app, "Scripts").wait(for: \.isSelected, toEqual: true, timeout: 5), "⌘1 is Scripts")
    }

    func testSpacePlaysAndArrowsGoToTheNeighbouringTakes() {
        let app = CueApp.launch(seeded: true, sampleVideo: true)
        XCTAssertTrue(app.element("ideaCard.field").exists(within: 15))
        tab(app, "Takes").tap()
        let row = app.takeRow(titled: "3 morning habits")
        XCTAssertTrue(row.exists(within: 5))
        row.tap()
        let play = app.buttons["Play"]
        XCTAssertTrue(play.exists(within: 10), "The review, paused")
        app.typeKey(XCUIKeyboardKey.space, modifierFlags: [])
        XCTAssertTrue(play.waitForNonExistence(timeout: 5), "Space plays")
        app.typeKey(XCUIKeyboardKey.space, modifierFlags: [])
        XCTAssertTrue(play.exists(within: 5), "Space pauses")

        // The take opened may be the first or the last: whichever arrow has a neighbour goes there, and the other one comes back.
        let pill = app.descendants(matching: .any)["review.takeLabel"]
        XCTAssertTrue(pill.exists(within: 5))
        let first = pill.label
        var back = XCUIKeyboardKey.leftArrow
        app.typeKey(XCUIKeyboardKey.rightArrow, modifierFlags: [])
        if !label(of: pill, leaves: first) {
            back = .rightArrow
            app.typeKey(XCUIKeyboardKey.leftArrow, modifierFlags: [])
        }
        XCTAssertTrue(label(of: pill, leaves: first), "An arrow goes to the neighbouring take")
        app.typeKey(back, modifierFlags: [])
        XCTAssertTrue(pill.wait(for: \.label, toEqual: first, timeout: 5), "The other arrow comes back")
    }

    /// A tab: at the top of a full-screen iPad, at the bottom of a narrow window (Split View, Stage Manager, windowed apps).
    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let top = app.cueTabs[name]
        return top.exists(within: 3) ? top : app.tabBars.buttons[name]
    }

    /// Whether `element`'s label changes from `label` within 4 s.
    private func label(of element: XCUIElement, leaves label: String) -> Bool {
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", label), object: element)
        return XCTWaiter().wait(for: [changed], timeout: 4) == .completed
    }
}
