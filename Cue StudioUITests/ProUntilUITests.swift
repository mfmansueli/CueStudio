//
//  ProUntilUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Pro that won't renew says until when, in the two places that already say Cue Pro; Pro that renews says what it always did.
@MainActor
final class ProUntilUITests: XCTestCase {
    private func labels(_ app: XCUIApplication, name: String) -> (card: String, row: String) {
        XCTAssertTrue(app.cueTabs["Profile"].exists(within: 20))
        app.cueTabs["Profile"].tap()
        let card = app.element("profile.manageButton")
        XCTAssertTrue(card.exists(within: 10))
        app.scroll(to: card)
        let cardLabel = card.label
        shot(app, "\(name)-profile")
        app.cueTabs["Settings"].tap()
        let row = app.element("settings.cuePro")
        app.scroll(to: row)
        shot(app, "\(name)-settings")
        return (cardLabel, row.label)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testProThatWontRenewSaysUntilWhen() {
        let app = CueApp.launch(seeded: true, pro: true, extraArguments: ["-uiTestProEnds", "90"])
        let (card, row) = labels(app, name: "ends")
        for label in [card, row] {
            XCTAssertTrue(label.contains("Cue Pro"), label)
            XCTAssertTrue(label.contains("Until "), label)
        }
        XCTAssertFalse(card.contains("ANNUAL"), card)
    }

    func testProThatRenewsSaysItsPlan() {
        let app = CueApp.launch(seeded: true, pro: true)
        let (card, row) = labels(app, name: "renews")
        XCTAssertTrue(card.contains("ANNUAL"), card)
        XCTAssertFalse(card.contains("Until "), card)
        XCTAssertFalse(row.contains("Until "), row)
    }
}
