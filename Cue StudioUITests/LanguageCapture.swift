//
//  LanguageCapture.swift
//  Cue StudioUITests
//

import XCTest

/// One locale's run of the 1.0.4 language pictures (`PartsRecorderLanguagesCaptureTests`, `ScriptEndLanguagesCaptureTests`,
/// `PartsTakesLanguagesCaptureTests`) at one text size: each picture with the accessibility hierarchy beside it (for `tools/contrast/audit.py`)
/// in `<TEST_RUNNER_CUE_LANGUAGES_DIR>/<size>/<locale>/`, Cue and the iPhone both in that locale. `TEST_RUNNER_CUE_AUDIT_SIZES` lists the sizes,
/// `default` and content size categories (`default,UICTContentSizeCategoryAccessibilityXXXL`; the default alone without it), one suite's own
/// list in `TEST_RUNNER_CUE_AUDIT_SIZES_<SUITE>` (`RECORDER`, `SCRIPTEND`, `TAKES`), and `TEST_RUNNER_CUE_AUDIT_LANGUAGES=de,ar` runs only
/// those locales. A screen that didn't open is a picture (`x_…`) and a line in `misses-<suite>.txt`, never a failure: one locale's miss
/// leaves the other pictures. On a real device, which can't write to the Mac's folder, the pictures and the misses are the result's own
/// attachments instead (`xcrun xcresulttool export attachments`), under the same names.
@MainActor
struct LanguageCapture {
    let locale: String
    private let suite: String
    private let folder: URL
    /// The content size category this run is at (nil: the default size).
    let size: String?

    private init(locale: String, suite: String, size: String?, root: URL) throws {
        self.locale = locale
        self.suite = suite
        self.size = size
        folder = root.appending(path: size ?? "default", directoryHint: .isDirectory).appending(path: locale, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A run for each text size the run asks for. Skips the test (before any launch) without a folder, or for a locale the run leaves out.
    static func runs(locale: String, suite: String) throws -> [LanguageCapture] {
        let environment = ProcessInfo.processInfo.environment
        guard let root = environment["CUE_LANGUAGES_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_LANGUAGES_DIR to capture") }
        if let only = environment["CUE_AUDIT_LANGUAGES"], !only.split(separator: ",").map(String.init).contains(locale) {
            throw XCTSkip("\(locale) is left out by TEST_RUNNER_CUE_AUDIT_LANGUAGES")
        }
        let list = environment["CUE_AUDIT_SIZES_\(suite.uppercased())"] ?? environment["CUE_AUDIT_SIZES"] ?? "default"
        let sizes = list.split(separator: ",").map { $0 == "default" ? nil : String($0) }
        #if targetEnvironment(simulator)
        let folder = URL(fileURLWithPath: root, isDirectory: true)
        #else
        let folder = FileManager.default.temporaryDirectory.appending(path: "LanguageCapture", directoryHint: .isDirectory)
        #endif
        return try sizes.map { try LanguageCapture(locale: locale, suite: suite, size: $0, root: folder) }
    }

    /// The seeded library in memory, Cue and the iPhone in the locale (the system's own words, menus and search field too).
    func launch(_ extraArguments: [String]) -> XCUIApplication {
        CueApp.launch(seeded: true, appLanguage: locale, systemLanguage: locale, contentSize: size, extraArguments: extraArguments)
    }

    /// `name`.png and `name`.txt, after `settle` seconds for the screen to stand still.
    func shot(_ app: XCUIApplication, _ name: String, settle: UInt32 = 1) {
        if settle > 0 { sleep(settle) }
        let picture = app.screenshot()
        #if !targetEnvironment(simulator)
        attach(XCTAttachment(screenshot: picture), name)
        #endif
        try? picture.pngRepresentation.write(to: folder.appending(path: "\(name).png"))
        try? app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
    }

    /// A screen or control that didn't come, added to the suite's own `misses-<suite>.txt` (two suites of one locale may run at once).
    func miss(_ what: String) {
        #if !targetEnvironment(simulator)
        attach(XCTAttachment(string: what), "misses-\(suite)")
        #endif
        let file = folder.appending(path: "misses-\(suite).txt")
        let before = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (before + what + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    #if !targetEnvironment(simulator)
    private func attach(_ attachment: XCTAttachment, _ name: String) {
        attachment.name = "\(size ?? "default")_\(locale)_\(name)"
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: name) { $0.add(attachment) }
    }
    #endif

    /// `miss` with a picture of the screen it stopped on (`x_<what>`).
    func miss(_ app: XCUIApplication, _ what: String) {
        let name = what.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        shot(app, "x_" + name, settle: 0)
        miss(what)
    }

    /// How far the text has scrolled, in percent: the script's own value ("45 %", "%45", or with direction marks around the sign, by
    /// locale). Nil while it isn't there.
    func textProgress(_ app: XCUIApplication) -> Int? {
        let text = app.element("prompter.text")
        guard text.exists, let value = text.value as? String else { return nil }
        return Int(value.filter { $0.isASCII && $0.isNumber })
    }

    /// Waits until `percent` of the text has scrolled past the guide, so a part stops on the words the walk wants whatever the screen,
    /// the text size or the run's speed. A fixed wait stopped parts past their sentence on a fast run or a big screen and, on a slow one,
    /// after the script's end, where the walk's ⏸ is ▶ and starts the text over from the top: that take covers the script from the top,
    /// a whole take, and its review opens instead of Part 2 is in (19/12/2026: Vietnamese on the iPhone 17e; Spanish, German and Arabic
    /// on the Pro Max). False, with a miss, when the text doesn't get there or is already at its end.
    func letTheTextReach(_ percent: Int, _ app: XCUIApplication, _ what: String) -> Bool {
        guard waitUntil(30, { (textProgress(app) ?? 0) >= percent }) else {
            miss(app, what)
            return false
        }
        guard (textProgress(app) ?? 0) < 100 else {
            miss(app, "\(what): the script's end came first")
            return false
        }
        return true
    }

    /// After ⏸: the text stands still, at least `percent` in and short of its end. A stalled simulator can land the tap many seconds late
    /// (16 s, Arabic on the Pro Max), past the script's end, where it is ▶: a miss that says so, and the walk stops there, so the whole
    /// take that follows isn't read as the app's mistake.
    func textWaits(past percent: Int, _ app: XCUIApplication, _ what: String) -> Bool {
        let first = textProgress(app), second = textProgress(app)
        if let first, first == second, (percent..<100).contains(first) { return true }
        miss(app, "\(what): not paused there, the tap came late")
        return false
    }

    /// Taps `element` once it can be touched. With `scrolls` (a page, a list, a sheet; not the camera, where a swipe moves the text), swipes
    /// the screen up to reach it below the fold: a lazy list or grid builds it only as it comes near.
    @discardableResult
    func tap(_ app: XCUIApplication, _ element: XCUIElement, _ what: String, timeout: TimeInterval = 10, scrolls: Bool = true) -> Bool {
        if !element.exists(within: timeout), scrolls {
            for _ in 0..<6 where !element.exists { app.swipeUp() }
        }
        if scrolls {
            for _ in 0..<4 where element.exists && !element.isHittable { app.swipeUp() }
        }
        guard element.exists, element.waitForHittable(timeout: 3) else {
            miss(app, what)
            return false
        }
        element.tap()
        return true
    }

    /// The script's page from Scripts, scrolling as far as its row (at the accessibility sizes a row takes most of the screen).
    func openScript(_ app: XCUIApplication, titled title: String) -> Bool {
        let row = app.staticTexts[title]
        _ = app.buttons["scripts.selectButton"].exists(within: 15)
        // In the list's upper part: at the largest size a row low on the screen counted as hittable under the composer and the tab bar,
        // where the tap never reached it (German, 19/12/2026).
        let height = app.frame.height
        func reachable() -> Bool { row.exists && row.isHittable && row.frame.midY < height * 0.6 }
        // A slow drag in the list's upper part: at the largest text size the composer covers the lower half, and swipes from the
        // middle of the screen left the list where it was (every locale, 390 × 844).
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        // Held at its end, so the list doesn't glide on past a row found hittable (German at the largest size, 19/12/2026).
        for _ in 0..<15 where !reachable() {
            from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        // Still not there: the search finds it by a word of its title.
        if !reachable(), let word = title.split(separator: " ").last {
            let magnifier = app.navigationBars.buttons["scripts.searchButton"]
            if magnifier.exists(within: 5) {
                magnifier.tap()
                let field = app.scriptsSearchField
                if field.exists(within: 5) { field.typeText(String(word)) }
                _ = row.waitForHittable(timeout: 5)
            }
        }
        guard row.exists, row.isHittable else {
            miss(app, "the row of " + title)
            return false
        }
        row.tap()
        guard app.pageBackButton.exists(within: 5) else {
            miss(app, "the page of " + title)
            return false
        }
        return true
    }
}
