//
//  LanguageCapture.swift
//  Cue StudioUITests
//

import XCTest

/// One locale's run of the 1.0.4 language pictures (`PartsRecorderLanguagesCaptureTests`, `PartsTakesLanguagesCaptureTests`) at one text
/// size: each picture with the accessibility hierarchy beside it (for `tools/contrast/audit.py`) in
/// `<TEST_RUNNER_CUE_LANGUAGES_DIR>/<size>/<locale>/`, Cue and the iPhone both in that locale. `TEST_RUNNER_CUE_AUDIT_SIZES` lists the sizes,
/// `default` and content size categories (`default,UICTContentSizeCategoryAccessibilityXXXL`; the default alone without it), and
/// `TEST_RUNNER_CUE_AUDIT_LANGUAGES=de,ar` runs only those locales. A screen that didn't open is a line in `misses.txt`, never a failure:
/// one locale's miss leaves the other pictures.
@MainActor
struct LanguageCapture {
    let locale: String
    private let folder: URL
    private let size: String?

    private init(locale: String, size: String?, root: URL) throws {
        self.locale = locale
        self.size = size
        folder = root.appending(path: size ?? "default", directoryHint: .isDirectory).appending(path: locale, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A run for each text size the run asks for. Skips the test (before any launch) without a folder, or for a locale the run leaves out.
    static func runs(locale: String) throws -> [LanguageCapture] {
        let environment = ProcessInfo.processInfo.environment
        guard let root = environment["CUE_LANGUAGES_DIR"] else { throw XCTSkip("Set TEST_RUNNER_CUE_LANGUAGES_DIR to capture") }
        if let only = environment["CUE_AUDIT_LANGUAGES"], !only.split(separator: ",").map(String.init).contains(locale) {
            throw XCTSkip("\(locale) is left out by TEST_RUNNER_CUE_AUDIT_LANGUAGES")
        }
        let sizes = (environment["CUE_AUDIT_SIZES"] ?? "default").split(separator: ",").map { $0 == "default" ? nil : String($0) }
        let folder = URL(fileURLWithPath: root, isDirectory: true)
        return try sizes.map { try LanguageCapture(locale: locale, size: $0, root: folder) }
    }

    /// The seeded library in memory, Cue and the iPhone in the locale (the system's own words, menus and search field too).
    func launch(_ extraArguments: [String]) -> XCUIApplication {
        CueApp.launch(seeded: true, appLanguage: locale, systemLanguage: locale, contentSize: size, extraArguments: extraArguments)
    }

    /// `name`.png and `name`.txt, after `settle` seconds for the screen to stand still.
    func shot(_ app: XCUIApplication, _ name: String, settle: UInt32 = 1) {
        if settle > 0 { sleep(settle) }
        try? app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
        try? app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
    }

    /// A screen or control that didn't come, added to `misses.txt`.
    func miss(_ what: String) {
        let file = folder.appending(path: "misses.txt")
        let before = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (before + what + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    /// Taps `element` once it can be touched, swiping the screen up (at most four times) to reach it below the fold.
    @discardableResult
    func tap(_ app: XCUIApplication, _ element: XCUIElement, _ what: String, timeout: TimeInterval = 10) -> Bool {
        guard element.exists(within: timeout) else {
            miss(what)
            return false
        }
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
        guard element.waitForHittable(timeout: 3) else {
            miss(what + " (not hittable)")
            return false
        }
        element.tap()
        return true
    }
}
