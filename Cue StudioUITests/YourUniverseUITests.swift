//
//  YourUniverseUITests.swift
//  Cue StudioUITests
//

import XCTest

/// 9.2 · Your universe, one per year: the live year, a sealed one, the planets and their popover, the share sheet, the story, and the two empty
/// states. The data comes from `-uiTestUniverse` (the board's APP DATA panel).
@MainActor
final class YourUniverseUITests: XCTestCase {
    private let year = Calendar.current.component(.year, from: .now)

    override func setUp() {
        continueAfterFailure = false
    }

    func testTheLiveYearShowsItsCountAndPlanets() {
        let app = openUniverse("sample")
        XCTAssertEqual(app.element("universe.headline").label, "23 VIDEOS SHARED IN \(year)")
        XCTAssertTrue(app.element("universe.yearPicker").exists)
        XCTAssertTrue(app.element("universe.planet.tiktok").exists)
        XCTAssertTrue(app.element("universe.planet.reels").exists)
        XCTAssertTrue(app.element("universe.planet.shorts").exists)
        XCTAssertFalse(app.element("universe.sealedBadge").exists)
        // The milestones are the creator's life (64 shared over two years): every icon is won, so no card promises one.
        XCTAssertFalse(app.element("universe.nextMilestone").exists)
        XCTAssertTrue(app.element("universe.share").exists)
        XCTAssertTrue(app.element("universe.theme.0").exists, "the themes sit under the map")
    }

    func testATapOnAPlanetSaysHowManyVideosAndHowFarTheNextDetailIs() {
        let app = openUniverse("sample")
        app.element("universe.planet.tiktok").tap()
        XCTAssertTrue(app.staticTexts["12 VIDEOS IN \(year)"].exists(within: 5))
        XCTAssertTrue(app.staticTexts["40 more to unlock brighter glow"].exists)
        XCTAssertTrue(app.buttons["universe.planetSeeInTakes"].exists)
    }

    func testThePreviousYearIsSealed() {
        let app = openUniverse("sample")
        app.buttons["universe.year.previous"].tap()
        XCTAssertEqual(app.element("universe.headline").label, "41 VIDEOS SHARED IN \(year - 1) · SEALED")
        XCTAssertTrue(app.element("universe.sealedBadge").exists(within: 3))
        XCTAssertTrue(app.element("universe.yearCard").exists, "a sealed year has its own card instead of the milestone")
        XCTAssertFalse(app.element("universe.nextMilestone").exists)
    }

    /// ‹ year › in the bar: the arrows change the year, and the one with no year past it is off.
    func testTheArrowsBesideTheYearChangeIt() {
        let app = openUniverse("sample")
        let previous = app.buttons["universe.year.previous"]
        let next = app.buttons["universe.year.next"]
        XCTAssertEqual(app.element("universe.year").label, "\(year)")
        XCTAssertFalse(next.isEnabled, "the live year is the newest")
        previous.tap()
        XCTAssertEqual(app.element("universe.year").label, "\(year - 1)")
        XCTAssertEqual(app.element("universe.headline").label, "41 VIDEOS SHARED IN \(year - 1) · SEALED")
        XCTAssertFalse(previous.isEnabled, "the sample has two years")
        next.tap()
        XCTAssertEqual(app.element("universe.headline").label, "23 VIDEOS SHARED IN \(year)")
    }

    /// The map has no swipe of its own: a swipe across it is iOS's back swipe, which goes back to Profile (the owner, 31/10/2026).
    func testASwipeOnTheMapGoesBack() {
        let app = openUniverse("sample")
        let profile = app.element("profile.universeLink")
        let core = app.element("universe.core")
        // From the core in the middle of the map (far from the edge) to the right, the length of a thumb's swipe. It ends about half the
        // screen on, so the back swipe finishes on the finger's speed: on a loaded Simulator (a Full's two clones, 24/11/2026) the touches
        // arrived late, the page followed a few points and slid back. Then the page is let settle and swiped again, as a person would; a map
        // that took the swipe for itself keeps both.
        for attempt in 0..<2 {
            let start = core.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 220, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
            if profile.exists(within: 3) || attempt > 0 || !core.exists { break }
            core.waitUntilStill()
        }
        XCTAssertTrue(profile.exists(within: 5))
        XCTAssertFalse(app.element("universe.screen").exists)
    }

    func testANewAccountHasNoSelectorAndRecordsFirst() {
        let app = openUniverse("newAccount")
        XCTAssertEqual(app.element("universe.headline").label, "NO VIDEOS SHARED YET")
        XCTAssertFalse(app.element("universe.yearPicker").exists)
        XCTAssertTrue(app.element("universe.caption").exists)
        XCTAssertTrue(app.element("universe.firstStar").exists)
        XCTAssertTrue(app.element("universe.record").exists)
        // The story is locked and says why.
        app.element("universe.reviewRow").tap()
        XCTAssertTrue(app.staticTexts["Share 3 videos to unlock it"].exists(within: 3))
        XCTAssertFalse(app.element("yearInReview.screen").exists)
    }

    func testANewYearOffersLastYearsUniverse() {
        let app = openUniverse("newYear")
        XCTAssertEqual(app.element("universe.headline").label, "0 VIDEOS SHARED IN \(year)")
        XCTAssertTrue(app.element("universe.firstStar").exists)
        XCTAssertTrue(app.buttons["Share my \(year - 1) universe"].exists)
        XCTAssertTrue(app.staticTexts["Your \(year - 1) in review"].exists)
    }

    func testTheShareSheetOffersImageOrVideoNumbersAndHandle() {
        let app = openUniverse("sample")
        app.element("universe.share").tap()
        XCTAssertTrue(app.element("universeShare.kind").exists(within: 5))
        XCTAssertTrue(app.switches["universeShare.numbers"].exists)
        XCTAssertTrue(app.switches["universeShare.handle"].exists)
        XCTAssertTrue(app.buttons["universeShare.save"].exists && app.buttons["universeShare.share"].exists)
        app.buttons["6 s video"].tap()
        XCTAssertTrue(app.buttons["universeShare.share"].isEnabled)
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(app.element("universe.screen").exists(within: 3))
    }

    func testTheStoryHasFiveSlidesAndEndsWithShare() {
        let app = openUniverse("sample")
        app.element("universe.reviewRow").tap()
        XCTAssertTrue(app.element("yearInReview.screen").exists(within: 5))
        XCTAssertFalse(app.element("yearInReview.share").exists)
        for _ in 0..<4 { app.element("yearInReview.next").tap() }
        XCTAssertTrue(app.element("yearInReview.share").exists(within: 3), "the last slide offers Share my \(year)")
        app.element("yearInReview.close").tap()
        XCTAssertTrue(app.element("universe.screen").exists(within: 3))
    }

    /// "See in Takes ›" on a planet: Takes opens with the yellow "{YEAR} · SHARED ✕" chip, and ✕ clears it.
    func testSeeInTakesOpensTakesWithTheScopeChip() {
        let app = openUniverse("sample", seeded: true)
        app.element("universe.planet.tiktok").tap()
        XCTAssertTrue(app.buttons["universe.planetSeeInTakes"].exists(within: 5))
        app.buttons["universe.planetSeeInTakes"].tap()
        let chip = app.element("takes.scopeChip")
        XCTAssertTrue(chip.exists(within: 5))
        XCTAssertTrue(app.staticTexts["\(year) · SHARED"].exists)
        chip.tap()
        XCTAssertFalse(chip.exists(within: 2))
    }

    // MARK: - Helpers

    private func openUniverse(_ data: String, seeded: Bool = false) -> XCUIApplication {
        let app = CueApp.launch(seeded: seeded, extraArguments: ["-uiTestUniverse", data])
        let tab = app.cueTabs["Profile"]
        XCTAssertTrue(tab.exists(within: 15))
        tab.tap()
        let link = app.element("profile.universeLink")
        XCTAssertTrue(link.exists(within: 5))
        link.tap()
        XCTAssertTrue(app.element("universe.screen").exists(within: 5))
        return app
    }
}
