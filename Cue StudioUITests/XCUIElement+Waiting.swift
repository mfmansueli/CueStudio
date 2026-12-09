//
//  XCUIElement+Waiting.swift
//  Cue StudioUITests
//

import XCTest

/// Waits that look at once and then every 0.1 s. XCTest's `waitForExistence` / `waitForNonExistence` take their first look
/// only after a second, even when the element is already there: with ~2,000 waits that was a third of the UI tests' time.
/// What only turns up while waiting came with a transition, and a tap the moment it appears can land before the screen takes
/// touches: the wait goes on 0.3 s more and until it stops moving.
@MainActor
extension XCUIElement {
    /// `waitForExistence(timeout:)` without its one-second first look.
    func exists(within timeout: TimeInterval) -> Bool {
        if exists { return true }
        guard poll(timeout, until: { exists }) else { return false }
        Thread.sleep(forTimeInterval: 0.3)
        waitUntilStill()
        return true
    }

    /// `waitForNonExistence(timeout:)` without its one-second first look.
    func isGone(within timeout: TimeInterval) -> Bool {
        !exists || poll(timeout, until: { !exists })
    }

    /// An `XCTNSPredicateExpectation` on the element (`label CONTAINS …`, `value == …`, `isSelected == true`) without its
    /// one-second first look.
    func matches(_ predicate: NSPredicate, within timeout: TimeInterval) -> Bool {
        predicate.evaluate(with: self) || poll(timeout, until: { predicate.evaluate(with: self) })
    }

    /// Exists and takes a tap (so a frozen app, or an element under a cover, fails here instead of passing).
    func waitForHittable(timeout: TimeInterval) -> Bool {
        matches(NSPredicate(format: "exists == true AND hittable == true"), within: timeout)
    }

    /// Until the element is in the same place twice in a row, 0.1 s apart (at most a second): a sheet sliding up, a tip
    /// growing in, a list still gliding after a swipe.
    func waitUntilStill() {
        let deadline = Date().addingTimeInterval(1)
        var last = frame
        repeat {
            Thread.sleep(forTimeInterval: 0.1)
            let now = frame
            if now == last { return }
            last = now
        } while Date() < deadline
    }

    /// A button that takes what was just typed (and turns off or goes once it has), tapped again when it is still there and on 3 s
    /// later. On a device the test runner's typing counts as a hardware keyboard and puts the on-screen one away; the next touch
    /// brings it back and moves the sheet under that touch, so the button only lit up (24/11/2026 on the iPad: Import my writing's
    /// Add text, Text to speech's Add). A person would tap again.
    func tapAfterTyping() {
        tap()
        guard !waitUntil(3, { !exists || !isEnabled }), isHittable else { return }
        waitUntilStill()
        tap()
    }

    /// A menu's item, tapped once it stops moving, until `result` (what it opens) shows. A tap while the menu was still opening is
    /// lost (the menu stays open, the item with it) and the item is tapped again; never once the item has gone or `result` is there:
    /// what it opened then sits where the item was (a second tap closed Script details from its ✕, 30/10/2026). On a loaded Simulator
    /// the script page's ••• menu, open and still, has also let both taps go by (two Fulls, 30/10/2026): then it is closed with a tap
    /// beside it and opened again from `menu`, as a person would. The item is tapped on its symbol and first words, not its middle: the
    /// middle of the ••• menu's first row sits over the page's platform chip, and iOS 27 lets a tap there go by (09/12/2026).
    func tapMenuItem(opening result: XCUIElement, reopening menu: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for attempt in 0..<2 {
            if attempt > 0 {
                XCUIApplication().coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.97)).tap()
                guard isGone(within: 3) else { break }
                menu.tap()
                guard exists(within: 5) else { break }
            }
            waitUntilStill()
            tapWhereItsWordsStart()
            let deadline = Date().addingTimeInterval(3)
            while !result.exists, exists, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
            if !result.exists, exists, isHittable { tapWhereItsWordsStart() }
            if result.exists(within: attempt > 0 ? 10 : 3) || !exists { break }
        }
        XCTAssertTrue(result.exists(within: 10), "\(self) didn't open \(result)", file: file, line: line)
    }

    /// A menu item tapped a quarter of the way in from its leading side, where its symbol and first words are (the symbol says which
    /// side leads: the right one in Arabic).
    private func tapWhereItsWordsStart() {
        let symbol = images.firstMatch
        let rightToLeft = symbol.exists && symbol.frame.midX > frame.midX
        coordinate(withNormalizedOffset: CGVector(dx: rightToLeft ? 0.75 : 0.25, dy: 0.5)).tap()
    }
}

@MainActor
extension XCUIElementQuery {
    /// `XCUIElement.matches(_:within:)` for a query (`count == 3`).
    func matches(_ predicate: NSPredicate, within timeout: TimeInterval) -> Bool {
        predicate.evaluate(with: self) || poll(timeout, until: { predicate.evaluate(with: self) })
    }
}

/// `matches(_:within:)` for what no single element says (a frame against another, a label read twice, a count): looks at once, then
/// every 0.1 s until `condition` holds or `timeout` runs out. XCTest's predicate expectations take their first look only after a second.
@MainActor
func waitUntil(_ timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        Thread.sleep(forTimeInterval: 0.1)
    }
    return condition()
}

/// Every 0.1 s until `condition` holds or `timeout` runs out.
private func poll(_ timeout: TimeInterval, until condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
        guard Date() < deadline else { return false }
        Thread.sleep(forTimeInterval: 0.1)
    } while !condition()
    return true
}
