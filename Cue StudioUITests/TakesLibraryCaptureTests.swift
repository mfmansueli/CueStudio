//
//  TakesLibraryCaptureTests.swift
//  Cue StudioUITests
//

import XCTest

/// A busy Takes (`-uiTestTakesLibrary`: 12 ready to post, 5 in edit, 2 to put together, 3 to pick, one waiting, 5 finished), photographed in the
/// list and in the grid, both halves, screen by screen, with the hierarchy for `tools/contrast/audit.py`. Opt-in:
/// `TEST_RUNNER_CUE_TAKES_DIR=<folder> [TEST_RUNNER_CUE_TAKES_LANGUAGE=pt,es] [TEST_RUNNER_CUE_TAKES_SCREENS=2]
/// [TEST_RUNNER_CUE_TAKES_SIZE=UICTContentSizeCategoryAccessibilityXXXL] scripts/test.sh only "Cue StudioUITests/TakesLibraryCaptureTests"`; nothing is asserted.
@MainActor
final class TakesLibraryCaptureTests: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment

    /// How far down each half is photographed (`TEST_RUNNER_CUE_TAKES_SCREENS`, 4 by default).
    private var screens: Int { environment["CUE_TAKES_SCREENS"].flatMap(Int.init) ?? 4 }

    private var folder: URL? { environment["CUE_TAKES_DIR"].map { URL(filePath: $0, directoryHint: .isDirectory) } }

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["CUE_TAKES_DIR"] != nil else { throw XCTSkip("Set TEST_RUNNER_CUE_TAKES_DIR") }
        continueAfterFailure = true
        executionTimeAllowance = 600
    }

    func testList() { walk("list") }
    func testGrid() { walk("grid") }

    private func walk(_ layout: String) {
        let languages = (environment["CUE_TAKES_LANGUAGE"] ?? "pt").split(separator: ",").map(String.init)
        for language in languages {
            let app = open(layout, language: language)
            let shelf = app.segmentedControls["takes.shelf"]
            guard shelf.exists(within: 15) else {
                XCTFail("Takes didn't open in \(language)")
                continue
            }
            photograph(app, "\(language)-\(layout)-tofinish", screens: screens)
            for _ in 0..<(screens + 1) where !shelf.isHittable { app.swipeDown(velocity: .fast) }
            shelf.buttons.element(boundBy: 1).tap()
            photograph(app, "\(language)-\(layout)-finished", screens: min(screens, 3))
        }
    }

    private func open(_ layout: String, language: String) -> XCUIApplication {
        let app = CueApp.launch(
            seeded: true, appLanguage: language, contentSize: environment["CUE_TAKES_SIZE"],
            extraArguments: ["-uiTestTakesLibrary", "-takesLayout", layout]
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
