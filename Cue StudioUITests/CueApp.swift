//
//  CueApp.swift
//  Cue StudioUITests
//

import UIKit
import XCTest

/// Launches Cue from a known state: in-memory storage, optionally seeded with the sample scripts,
/// and a predictable AI (or none) so tests never wait for a model.
@MainActor
enum CueApp {
    enum AIMode {
        /// Instant, fixed answers.
        case stub
        /// A device without Apple Intelligence.
        case none
        /// The iPhone's own Apple Intelligence (device runs that measure what a real request costs).
        case appleIntelligence
    }

    /// `sampleVideo` puts small real videos behind the "3 morning habits" takes (for Quick edit).
    /// `remoteConnects` makes a pretend iPad join as soon as remote pairing starts.
    /// `appLanguage` starts Cue's interface in that `.lproj` as if picked in Language & Region;
    /// `systemLanguage` launches as if the iPhone were in that language. Nothing animates (`-uiTestFastAnimations`)
    /// unless `animations` asks for the real ones.
    static func launch(
        seeded: Bool, pro: Bool = false, ai: AIMode = .stub, sampleVideo: Bool = false, remoteConnects: Bool = false,
        appLanguage: String? = nil, systemLanguage: String? = nil, contentSize: String? = nil, animations: Bool = false,
        extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"] + extraArguments
        if seeded { app.launchArguments.append("-uiTestSeedSamples") }
        if sampleVideo { app.launchArguments.append("-uiTestSampleVideo") }
        if remoteConnects { app.launchArguments.append("-uiTestRemoteConnects") }
        if pro { app.launchArguments.append("-uiTestPro") }
        // `TEST_RUNNER_CUE_UI_ANIMATIONS=1` runs every test with the real animations, to compare.
        if !animations, ProcessInfo.processInfo.environment["CUE_UI_ANIMATIONS"] == nil {
            app.launchArguments.append("-uiTestFastAnimations")
        }
        if let appLanguage { app.launchArguments += ["-uiTestAppLanguage", appLanguage] }
        if let systemLanguage { app.launchArguments += ["-AppleLanguages", "(\(systemLanguage))"] }
        // The tests read English: on an iPhone set to another language (device-ui) the app starts in English unless a test asks
        // for a language; the region (decimals, dates) stays the iPhone's.
        if appLanguage == nil, systemLanguage == nil { app.launchArguments += ["-AppleLanguages", "(en)"] }
        if let contentSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize] }
        switch ai {
        case .stub: app.launchArguments.append("-uiTestStubAI")
        case .none: app.launchArguments.append("-uiTestNoAI")
        case .appleIntelligence: break
        }
        turnTheIPad()
        app.launch()
        return app
    }

    /// `TEST_RUNNER_CUE_UI_ORIENTATION=landscape` (or `portrait`) runs every test with the iPad turned that way from the launch on; an
    /// iPhone, and a run that names none, stay as they are.
    private static func turnTheIPad() {
        guard UIDevice.current.userInterfaceIdiom == .pad, let named = ProcessInfo.processInfo.environment["CUE_UI_ORIENTATION"] else { return }
        XCUIDevice.shared.orientation = named == "landscape" ? .landscapeLeft : .portrait
    }

    /// Takes › the take titled `title`, tapped: its review opens.
    static func openTake(
        _ app: XCUIApplication, titled title: String = "3 morning habits", file: StaticString = #filePath, line: UInt = #line
    ) {
        let tab = app.cueTabs["Takes"]
        XCTAssertTrue(tab.exists(within: 15), "No Takes tab", file: file, line: line)
        tab.tap()
        let row = app.takeRow(titled: title)
        XCTAssertTrue(row.exists(within: 5), "No take titled \(title)", file: file, line: line)
        row.tap()
    }
}

extension XCUIApplication {
    /// The first element of any type with this accessibility identifier.
    func element(_ id: String) -> XCUIElement {
        descendants(matching: .any)[id].firstMatch
    }

    /// Swipes up until `element` can be tapped, at most eight times, then checks it is there. One question to the app per
    /// swipe (`isHittable` is false for an element that doesn't exist yet). With `container`, the swipes go to it while it is
    /// on screen (a sheet's own scroll view), to the screen otherwise.
    func scroll(to element: XCUIElement, in container: XCUIElement? = nil, file: StaticString = #filePath, line: UInt = #line) {
        var swipes = 0
        while swipes < 8, !element.isHittable {
            if let container, container.exists {
                container.swipeUp()
            } else {
                // Along the left edge, clear of the rows' controls: a swipe through the middle can land on a slider's thumb, which takes
                // the drag (its fine adjustment) instead of scrolling the page.
                let from = coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.72))
                // Held at the end so the list stops under the finger: a tap while it still glides only stops it.
                from.press(
                    forDuration: 0.05, thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.3)),
                    withVelocity: .default, thenHoldForDuration: 0.1
                )
            }
            swipes += 1
        }
        XCTAssertTrue(element.exists(within: 5), "Scrolled eight times and \(element) isn't there", file: file, line: line)
        // A swipe glides on after the finger lifts: a tap while the list still moves can miss.
        if swipes > 0 { element.waitUntilStill() }
    }

    /// `scroll(to:)`, then on to where the list ends when `element` is still under the tab bar: the last row of a page counts as
    /// hittable there, and a tap on it lands on a tab (on the selected one it goes back to the tab's root).
    func scrollAboveTabBar(to element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        scroll(to: element, file: file, line: line)
        for _ in 0..<3 where cueTabBar.exists && element.frame.maxY > cueTabBar.frame.minY {
            swipeUp()
        }
        let limit = cueTabBar.exists ? cueTabBar.frame.minY : frame.maxY
        XCTAssertLessThanOrEqual(element.frame.maxY, limit, "\(element) is under the tab bar", file: file, line: line)
    }

    /// The script page's "Ready to record", beside "Draft" (`pageDraftChoice`): the lit one of the two is selected.
    var pageReadyToggle: XCUIElement { descendants(matching: .any)["page.readyToggle"].firstMatch }

    /// The script page's "Draft", beside "Ready to record".
    var pageDraftChoice: XCUIElement { descendants(matching: .any)["page.draftChoice"].firstMatch }

    /// The script page's back button: the navigation bar's own (v30).
    var pageBackButton: XCUIElement { navigationBars.buttons["BackButton"].firstMatch }

    /// The search at the top of Scripts' list (opened by the bar's magnifier, the dock stays): its field.
    var scriptsSearchField: XCUIElement { descendants(matching: .any)["scripts.search"].searchFields.firstMatch }

    /// Opens Scripts' search with the bar's magnifier and returns its field, which has the keyboard.
    @discardableResult
    func openScriptsSearch(timeout: TimeInterval = 15) -> XCUIElement {
        let magnifier = navigationBars.buttons["scripts.searchButton"]
        XCTAssertTrue(magnifier.exists(within: timeout), "No magnifier in Scripts' bar")
        magnifier.tap()
        let field = scriptsSearchField
        XCTAssertTrue(field.exists(within: 5), "The magnifier didn't open the search")
        XCTAssertTrue(keyboards.firstMatch.exists(within: 5), "The search opened without the keyboard")
        return field
    }

    /// The system tab bar: its buttons are the five tabs, in order Scripts, Takes, Record, Profile, Settings. On iPad (iPadOS 18 and
    /// later) the tabs sit at the top of the window with no tab bar element: their row is the deepest element holding its first and its
    /// last tab, named as one snapshot of the window shows them, in whatever language the app speaks.
    var cueTabBar: XCUIElement {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return tabBars.firstMatch }
        let deadline = Date.now.addingTimeInterval(10)
        repeat {
            if let (first, last) = topTabNames() ?? Self.seenTabNames {
                let rows = otherElements.containing(.button, identifier: first).containing(.button, identifier: last)
                if let row = rows.allElementsBoundByIndex.last { return row }
            }
            RunLoop.current.run(until: .now.addingTimeInterval(0.5))
        } while Date.now < deadline
        return tabBars.firstMatch
    }

    /// The five tabs. On iPad each tab is a button holding a copy of itself: only the row's own buttons count.
    var cueTabs: XCUIElementQuery {
        UIDevice.current.userInterfaceIdiom == .pad ? cueTabBar.children(matching: .button) : tabBars.firstMatch.buttons
    }

    /// The names the last snapshot with the tabs in it gave. With a sheet over the window a real iPad's snapshot holds the sheet
    /// alone, while queries still reach the tabs under it (24/11/2026, iPad Pro 11", Start recording): the names read before the
    /// sheet came find them. Names from another launch (another language) find no row, and the wait goes on.
    @MainActor private static var seenTabNames: (String, String)?

    /// The first and last of the iPad's top tabs: the row whose own children are all buttons (four or more), each holding a button
    /// with its own name.
    private func topTabNames() -> (String, String)? {
        guard let root = try? snapshot() else { return nil }
        var pending = [root]
        while let node = pending.popLast() {
            let children = node.children
            let tabs = children.filter { child in
                child.elementType == .button && child.children.count == 1
                    && child.children[0].elementType == .button && child.children[0].label == child.label
            }
            if tabs.count >= 4, tabs.count == children.count, let first = tabs.first?.label, let last = tabs.last?.label {
                Self.seenTabNames = (first, last)
                return (first, last)
            }
            pending.append(contentsOf: children)
        }
        return nil
    }

    /// Opens Find inspiration from the dock's lightbulb ("+" › Let Cue draft it opens the dock's field instead).
    func openIdeas() {
        let bulb = buttons["ideaCard.inspirationButton"]
        XCTAssertTrue(bulb.exists(within: 15), "No lightbulb on the dock")
        bulb.tap()
        XCTAssertTrue(descendants(matching: .any)["inspiration.sheet"].exists(within: 5), "No Find inspiration")
    }

    /// A script's row on Scripts, scrolled into reach.
    func scriptRow(_ title: String) -> XCUIElement {
        let row = staticTexts[title]
        // Rows are built as they come into view: scroll until this one is there and can be touched.
        _ = buttons["scripts.selectButton"].exists(within: 15)
        for _ in 0..<8 where !(row.exists && row.isHittable) { swipeUp() }
        XCTAssertTrue(row.exists, title)
        return row
    }

    /// Opens a script's page: a tap on its row opens it, whatever its state (a recorded one's videos are its "×n ›").
    func openScriptPage(titled title: String) {
        scriptRow(title).tap()
        XCTAssertTrue(pageBackButton.exists(within: 5), "No page for \(title)")
    }

    /// Studio mode from a row's menu (the row's own Studio button is gone in v29).
    /// The Takes row of the take titled `title` (in the seeded library, "3 morning habits" is the one with the sample video).
    func takeRow(titled title: String = "3 morning habits") -> XCUIElement {
        buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.' AND label CONTAINS %@", title)).firstMatch
    }

    func openStudio(titled title: String) {
        scriptRow(title).press(forDuration: 1.2)
        let studio = buttons["Studio mode"]
        XCTAssertTrue(studio.exists(within: 5), "No Studio mode in the menu of \(title)")
        studio.tap()
    }
}
