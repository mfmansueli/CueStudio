//
//  TabBarUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The tab bar is the system's (Liquid Glass): each tab becomes the selected one, the tab's content runs under the bar, and the bar
/// never draws back while a list scrolls. Record opens "Start recording" without becoming selected (`CreateScriptUITests`).
/// `TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>`
/// saves a picture of each tab.
@MainActor
final class TabBarUITests: XCTestCase {
    private let tabs = ["Scripts", "Takes", "Profile", "Settings"]

    func testEachTabIsSelectedAndTheBarIsTheSystemsOwn() throws {
        let app = CueApp.launch(seeded: true)
        XCTAssertTrue(app.cueTabBar.exists(within: 15), "The native tab bar isn't there")
        let folder = ProcessInfo.processInfo.environment["CUE_SCREENSHOT_DIR"]

        for name in tabs {
            let tab = app.cueTabs[name]
            XCTAssertTrue(tab.exists(within: 5), "No \(name) tab")
            tab.tap()
            XCTAssertTrue(tab.isSelected, "\(name) isn't selected after a tap")
            for other in tabs where other != name {
                XCTAssertFalse(app.cueTabs[other].isSelected, "\(other) is selected with \(name)")
            }
            if let folder {
                sleep(1)
                let directory = URL(fileURLWithPath: folder, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try app.screenshot().pngRepresentation.write(to: directory.appending(path: "tabbar-\(name.lowercased()).png"))
            }
        }
    }

    /// The bar never draws back into the small pill while a list scrolls: every tab stays in reach. Takes is the list
    /// that drew it back under `.onScrollDown`; the drawn-back bar keeps its frame but leaves one "Collapsed" button.
    func testTheBarStaysWholeWhileAListScrolls() {
        let app = CueApp.launch(seeded: true)
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 15))
        takes.tap()
        XCTAssertTrue(app.descendants(matching: .any)["takes.pipeline"].firstMatch.exists(within: 5), "Takes isn't up")

        for _ in 0..<3 { app.swipeUp() }
        // Give the bar the moment it would take to draw back, then look.
        sleep(1)

        XCTAssertEqual(app.cueTabs.count, 5, "The tab bar drew back while the list scrolled")
        for name in tabs + ["Record"] {
            XCTAssertTrue(app.cueTabs[name].isHittable, "\(name) is out of reach after scrolling")
        }
    }
}
