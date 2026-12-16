//
//  TextPresetsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Text style's effects and a text handled by hand on the preview, on a title added to the design's demo take: an effect
/// goes on the creator's own words where the text already is, its settings show only while it has one and come off with it;
/// two fingers resize and turn the text, one finger moves it, each gesture one undo step.
@MainActor
final class TextPresetsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAnEffectGoesOnTheCreatorsWordsWhereTheTextIs() {
        let app = EditorApp.open(demo: true)
        addTitle(app)
        let handle = app.descendants(matching: .any)["edit.textHandle"].firstMatch
        XCTAssertTrue(handle.exists(within: 5))
        let preview = app.descendants(matching: .any)["edit.preview"].firstMatch
        let place = spot(of: handle, in: preview)
        let field = app.textFields["edit.textField"]
        let words = field.value as? String
        // The six effects, ahead of the styles.
        for effect in ["gold", "wave", "pop3D", "neon", "headline", "sheen"] {
            XCTAssertTrue(app.buttons["edit.style.\(effect)"].exists(within: 5), effect)
        }
        XCTAssertFalse(app.buttons["edit.textEffect.remove"].exists)
        EditorApp.capture(app, "text-animated")
        app.buttons["edit.style.gold"].tap()
        // On the one text the preview shows, the picked look says it (only VoiceOver hears "Gold metal on this text"): no toast.
        XCTAssertTrue(app.buttons["edit.style.gold"].matches(NSPredicate(format: "selected == true"), within: 3))
        XCTAssertFalse(EditorApp.toastSays(app, "Gold metal", timeout: 1))
        // The words and the place stay the creator's.
        XCTAssertEqual(field.value as? String, words)
        // In the video: picking a look brings Reset and ▶ PREVIEW into the header, whose title goes under them, and the video gives that
        // row (owner, 17/11/2026), so on the screen the text moves with the video, never in it.
        XCTAssertTrue(
            waitUntil {
                let now = self.spot(of: handle, in: preview)
                return hypot(now.x - place.x, now.y - place.y) < 0.02
            },
            "\(handle.frame) in \(preview.frame)"
        )
        XCTAssertTrue(app.buttons["edit.style.gold"].isSelected)
        EditorApp.capture(app, "text-effect-gold")
        // Its settings, then still: the finish stays and Duration goes.
        XCTAssertTrue(app.buttons["edit.panel.preview"].exists(within: 3))
        XCTAssertTrue(app.descendants(matching: .any)["edit.textEffect.duration"].exists)
        app.buttons["edit.textEffect.motion.still"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["edit.textEffect.duration"].isGone(within: 3))
        app.buttons["edit.panel.tab.styles"].tap()
        EditorApp.capture(app, "text-styles")
        EditorApp.showTextTab(app, "font")
        EditorApp.capture(app, "text-custom-font")
        // Custom › Color offers the metal, and says why there's no background.
        EditorApp.showTextTab(app, "color")
        XCTAssertTrue(app.buttons["edit.textEffect.tone.rose"].exists(within: 3))
        XCTAssertTrue(app.descendants(matching: .any)["edit.textEffect.colorNote"].exists)
        EditorApp.capture(app, "text-custom-color")
        app.buttons["edit.textEffect.tone.rose"].tap()
        EditorApp.showTextTab(app, "animated")
        // Off again: the type stays, the effect's settings go.
        let remove = app.buttons["edit.textEffect.remove"]
        XCTAssertTrue(remove.exists(within: 3))
        remove.tap()
        XCTAssertTrue(remove.isGone(within: 3))
        XCTAssertEqual(field.value as? String, words)
        // Undo brings the effect back.
        app.buttons["edit.undoButton"].tap()
        XCTAssertTrue(remove.exists(within: 3))
    }

    func testTheEffectsOwnWayInAndAMotionAreOneAtATime() {
        let app = EditorApp.open(demo: true)
        addTitle(app)
        app.buttons["edit.style.wave"].tap()
        // Custom › Motion: the effect's own way in is the one picked.
        EditorApp.showTextTab(app, "motion")
        let own = app.buttons["edit.motion.preset.effect"]
        XCTAssertTrue(own.exists(within: 3))
        XCTAssertTrue(own.isSelected)
        // A Motion instead: the effect stays, still, and says so.
        app.buttons["edit.motion.preset.fade"].tap()
        XCTAssertTrue(waitUntil { app.buttons["edit.motion.preset.fade"].isSelected && !own.isSelected })
        XCTAssertTrue(app.descendants(matching: .any)["edit.motion.effectNote"].exists(within: 3))
        XCTAssertTrue(app.buttons["edit.panel.preview"].exists)
        EditorApp.capture(app, "text-custom-motion")
        EditorApp.showTextTab(app, "animated")
        XCTAssertTrue(app.buttons["edit.textEffect.motion.still"].exists(within: 3))
        XCTAssertTrue(app.buttons["edit.textEffect.motion.still"].isSelected)
        // A card that moves plays as it shows: the Motion goes, with Undo.
        app.buttons["edit.style.gold"].tap()
        XCTAssertTrue(EditorApp.toastSays(app, "Motion removed"))
        EditorApp.capture(app, "text-motion-removed")
        XCTAssertTrue(app.buttons["edit.textEffect.motion.animated"].isSelected)
        EditorApp.showTextTab(app, "motion")
        XCTAssertTrue(own.exists(within: 3))
        XCTAssertTrue(own.isSelected)
        XCTAssertFalse(app.buttons["edit.motion.preset.fade"].isSelected)
    }

    func testTwoFingersResizeAndTurnATextEachInOneUndoStep() {
        let app = EditorApp.open(demo: true)
        addTitle(app)
        app.buttons["edit.panel.apply"].tap()
        let handle = app.descendants(matching: .any)["edit.textHandle"].firstMatch
        XCTAssertTrue(handle.exists(within: 5))
        let start = settledFrame(of: handle)
        handle.pinch(withScale: 1.7, velocity: 1.5)
        // Its box keeps the room it has on the video: bigger letters break in more lines, so it grows taller.
        XCTAssertTrue(waitUntil { handle.frame.height > start.height * 1.3 }, "\(handle.frame) vs \(start)")
        let grown = settledFrame(of: handle)
        // Bigger by a pinch, and its middle where it was (give or take the fingers' drift).
        XCTAssertLessThan(hypot(middle(grown).x - middle(start).x, middle(grown).y - middle(start).y), 24)
        handle.rotate(.pi / 4, withVelocity: 1.5)
        // Turned, its tall box reaches wider on the screen than it did.
        XCTAssertTrue(waitUntil { handle.frame.width > grown.width * 1.3 }, "\(handle.frame) vs \(grown)")
        EditorApp.capture(app, "text-turned")
        let undo = app.buttons["edit.undoButton"]
        undo.tap()
        XCTAssertTrue(waitUntil { abs(handle.frame.width - grown.width) < 3 }, "Undo takes the turn alone: \(handle.frame) vs \(grown)")
        undo.tap()
        XCTAssertTrue(waitUntil { abs(handle.frame.height - start.height) < 3 }, "Undo takes the pinch alone: \(handle.frame) vs \(start)")
    }

    /// Pinched, a title keeps its room on the video and breaks its lines anew: smaller, its words join in fewer lines; bigger, they break
    /// in more instead of running off the screen. Undo brings the size and the lines back.
    func testAPinchBreaksTheLinesAnew() {
        let words = "Como gravar videos melhores"
        let app = EditorApp.open(demo: true)
        addTitle(app, words: words)
        app.buttons["edit.panel.apply"].tap()
        // By its words: the demo has titles of its own, each with a handle where it shows.
        let handle = app.buttons.matching(NSPredicate(format: "identifier == 'edit.textHandle' AND label ==[c] %@", words)).firstMatch
        XCTAssertTrue(handle.exists(within: 5))
        let start = settledFrame(of: handle)
        EditorApp.capture(app, "text-lines-1-before")
        handle.pinch(withScale: 0.5, velocity: -1.5)
        // The pinch starts at the box's corners, so with a finger on ✕: that doesn't delete the title.
        XCTAssertFalse(EditorApp.toastSays(app, "Text deleted", timeout: 1))
        XCTAssertTrue(waitUntil { handle.frame.height < start.height * 0.6 }, "\(handle.frame) vs \(start)")
        let small = settledFrame(of: handle)
        // Its letters are half as big, but its box is far wider than half: the words joined in fewer lines.
        XCTAssertGreaterThan(small.width, start.width * 0.7, "\(small) vs \(start)")
        EditorApp.capture(app, "text-lines-2-smaller")
        let undo = app.buttons["edit.undoButton"]
        undo.tap()
        XCTAssertTrue(
            waitUntil { abs(handle.frame.height - start.height) < 3 && abs(handle.frame.width - start.width) < 3 }, "\(handle.frame) vs \(start)"
        )
        handle.pinch(withScale: 1.5, velocity: 1.5)
        // Taller than its letters grew, and no wider than the video: more lines.
        XCTAssertTrue(waitUntil { handle.frame.height > start.height * 1.75 }, "\(handle.frame) vs \(start)")
        let preview = app.descendants(matching: .any)["edit.preview"].firstMatch
        XCTAssertLessThanOrEqual(settledFrame(of: handle).width, preview.frame.width + 1)
        EditorApp.capture(app, "text-lines-3-bigger")
        undo.tap()
        XCTAssertTrue(waitUntil { abs(handle.frame.height - start.height) < 3 }, "\(handle.frame) vs \(start)")
    }

    /// Lock holds on the preview: a locked text dragged stays where it is, the toast says so with Unlock, and unlocked it moves.
    func testALockedTextStaysPutOnThePreviewAndSaysHowToUnlock() {
        let app = EditorApp.open(demo: true)
        addTitle(app)
        app.buttons["edit.panel.apply"].tap()
        let handle = app.descendants(matching: .any)["edit.textHandle"].firstMatch
        XCTAssertTrue(handle.exists(within: 5))
        EditorApp.tapTool(app, "lock")
        XCTAssertTrue(EditorApp.toastSays(app, "Locked in place"))
        // A picked, locked text has a lock where its corner handle was.
        XCTAssertTrue(app.buttons["edit.textLocked"].exists(within: 3))
        XCTAssertFalse(app.buttons["edit.textScale"].exists)
        let start = settledFrame(of: handle)
        let from = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: 300, thenHoldForDuration: 0.2)
        XCTAssertTrue(EditorApp.toastSays(app, "Locked in place"))
        XCTAssertLessThan(abs(middle(settledFrame(of: handle)).y - middle(start).y), 3, "A locked text doesn't follow the finger")
        // The editor's toast (the screen under it has a toast host of its own).
        XCTAssertTrue(app.buttons["toast.action"].firstMatch.exists(within: 3))
        let unlock = app.buttons.matching(identifier: "toast.action").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertEqual(unlock?.label, "Unlock")
        unlock?.tap()
        XCTAssertTrue(EditorApp.toastSays(app, "Unlocked"))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: 300, thenHoldForDuration: 0.2)
        XCTAssertTrue(waitUntil { abs(self.middle(handle.frame).y - self.middle(start).y - 90) < 12 }, "\(handle.frame) vs \(start)")
    }

    func testOneFingerMovesATextAndTheCornerTurnsIt() {
        let app = EditorApp.open(demo: true)
        addTitle(app)
        app.buttons["edit.panel.apply"].tap()
        let handle = app.descendants(matching: .any)["edit.textHandle"].firstMatch
        XCTAssertTrue(handle.exists(within: 5))
        let start = settledFrame(of: handle)
        let from = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: 300, thenHoldForDuration: 0.2)
        XCTAssertTrue(waitUntil { abs(self.middle(handle.frame).y - self.middle(start).y - 90) < 12 }, "\(handle.frame) vs \(start)")
        let moved = handle.frame
        // The corner handle: dragged round the text's middle, it turns it.
        let corner = app.buttons["edit.textScale"]
        XCTAssertTrue(corner.exists(within: 3))
        let grip = corner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let round = grip.withOffset(CGVector(dx: -moved.width / 2, dy: moved.width / 2))
        grip.press(forDuration: 0.1, thenDragTo: round, withVelocity: 200, thenHoldForDuration: 0.2)
        XCTAssertTrue(waitUntil { handle.frame.height > moved.height * 1.3 }, "\(handle.frame) vs \(moved)")
        app.buttons["edit.undoButton"].tap()
        XCTAssertTrue(waitUntil { abs(handle.frame.height - moved.height) < 3 })
    }

    // MARK: - Helpers

    /// Text › Title at the playhead, its words typed (as a creator wrote them), the keyboard put away by the Presets tab: Text
    /// style open on the new text.
    private func addTitle(_ app: XCUIApplication, words: String = "ola tudo bem") {
        EditorApp.tapTool(app, "text")
        EditorApp.tapTool(app, "title")
        let field = app.textFields["edit.textField"]
        XCTAssertTrue(field.exists(within: 5))
        if let current = field.value as? String, !current.isEmpty, current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(words)
        EditorApp.showTextTab(app, "animated")
        XCTAssertTrue(app.keyboards.firstMatch.isGone(within: 3))
    }

    private func middle(_ frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }

    /// Where `element`'s middle is in the video, from its top left (0, 0) to its bottom right (1, 1).
    private func spot(of element: XCUIElement, in preview: XCUIElement) -> CGPoint {
        let frame = preview.frame
        guard frame.width > 0, frame.height > 0 else { return .zero }
        let point = middle(element.frame)
        return CGPoint(x: (point.x - frame.minX) / frame.width, y: (point.y - frame.minY) / frame.height)
    }

    /// `element`'s frame once it stays put: the video grows back as a panel goes (0.3 s), and a text over it with it.
    private func settledFrame(of element: XCUIElement) -> CGRect {
        var frame = element.frame
        for _ in 0..<20 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let next = element.frame
            if next == frame { break }
            frame = next
        }
        return frame
    }
}
