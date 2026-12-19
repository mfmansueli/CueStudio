//
//  TakesLibraryCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// A busy Takes (`-uiTestTakesLibrary`: 12 ready to post, 5 in edit, 2 to put together, 3 to pick, one waiting, 5 finished), photographed in the
/// list and in the grid, both halves and the search, screen by screen, with the hierarchy for `tools/contrast/audit.py`. Opt-in:
/// `TEST_RUNNER_CUE_TAKES_DIR=<folder> [TEST_RUNNER_CUE_TAKES_LANGUAGE=pt] [TEST_RUNNER_CUE_TAKES_SIZE=UICTContentSizeCategoryAccessibilityXXXL]
/// scripts/test.sh only "Cue StudioUITests/TakesLibraryCaptureTests"`; nothing is asserted.
@MainActor
final class TakesLibraryCaptureTests: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment

    private var folder: URL? { environment["CUE_TAKES_DIR"].map { URL(filePath: $0, directoryHint: .isDirectory) } }

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["CUE_TAKES_DIR"] != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_TAKES_DIR") }
        continueAfterFailure = true
        executionTimeAllowance = 600
    }

    func testList() { walk("list") }
    func testGrid() { walk("grid") }

    private func walk(_ layout: String) {
        for order in ["nearest", "work"] {
            let app = open(layout, extra: order == "work" ? ["-uiTestTakesWorkOrder"] : [])
            guard app.segmentedControls["takes.shelf"].exists(within: 15) else { return XCTFail("Takes didn't open") }
            photograph(app, "\(layout)-tofinish-\(order)", screens: 4)
            guard order == "nearest" else { continue }
            app.swipeDown(velocity: .fast)
            app.swipeDown(velocity: .fast)
            app.segmentedControls["takes.shelf"].buttons.element(boundBy: 1).tap()
            photograph(app, "\(layout)-finished", screens: 2)
        }
    }

    private func open(_ layout: String, extra: [String]) -> XCUIApplication {
        let app = CueApp.launch(
            seeded: true, appLanguage: environment["CUE_TAKES_LANGUAGE"] ?? "pt", contentSize: environment["CUE_TAKES_SIZE"],
            extraArguments: ["-uiTestTakesLibrary", "-takesLayout", layout] + extra
        )
        let tab = app.cueTabBar.buttons.element(boundBy: 1)
        if tab.exists(within: 15) { tab.tap() }
        return app
    }

    private func photograph(_ app: XCUIApplication, _ name: String, screens: Int) {
        for screen in 1...screens {
            // A short rest: the scroll's end and the tab bar's glass settle.
            sleep(1)
            save(app, "\(name)-\(screen)")
            if screen < screens {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
        }
    }

    private func save(_ app: XCUIApplication, _ name: String) {
        guard let folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appending(path: name + ".png"))
        try? app.debugDescription.write(to: folder.appending(path: name + ".txt"), atomically: true, encoding: .utf8)
    }
}
