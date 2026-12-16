//
//  CaptionTranslationDeviceUITests.swift
//  Cue StudioUITests
//

import Translation
import XCTest

/// Captions translated on a real iPhone (the Simulator has no Apple Translation), as a creator reported one that never ended
/// (16/12/2026): the same language asked for again, after Undo, stayed on "Translating on your iPhone…" for good. Each language is
/// asked for twice and both have to end; before them the log says which ones this iPhone has and which it would download (the
/// system asks first). In memory: nothing stays on the iPhone. Opt-in:
/// `CUE_DEVICE=… TEST_RUNNER_CUE_TRANSLATION=es-ES,ja-JP scripts/test.sh device-ui CaptionTranslationDeviceUITests`.
@MainActor
final class CaptionTranslationDeviceUITests: XCTestCase {
    private static let targets = [
        "en", "es", "fr", "de", "it", "ja", "ko", "zh-Hans", "zh-Hant", "hi", "id", "ar", "tr", "th", "vi", "nl", "sv", "da", "nb",
    ]

    override func setUp() {
        continueAfterFailure = false
    }

    func testTheSameLanguageCanBeAskedForAgain() async throws {
        guard let languages = ProcessInfo.processInfo.environment["CUE_TRANSLATION"] else {
            throw XCTSkip("On an iPhone: TEST_RUNNER_CUE_TRANSLATION=es-ES,ja-JP")
        }
        for target in Self.targets {
            let status = await LanguageAvailability().status(from: Locale.Language(identifier: "pt"), to: Locale.Language(identifier: target))
            print("TRANSLATION here: pt to \(target) \(status)")
        }
        let app = EditorApp.open(demo: true, animations: true)
        CreatorWorkflow("translation", app: app).tool("captions")
        for language in languages.split(separator: ",").map(String.init) {
            for attempt in 1 ... 2 {
                let row = app.buttons["edit.captionsTranslation.\(language)"]
                if !row.exists { app.buttons["edit.captionsTranslateButton"].tap() }
                XCTAssertTrue(row.exists(within: 5), "No \(language) under Translate")
                app.scroll(to: row)
                row.tap()
                XCTAssertTrue(ends(app, "\(language) \(attempt)"), "\(language) \(attempt) never ended")
                // Taken back, so the next one is asked for from nothing.
                app.buttons["edit.undoButton"].tap()
            }
        }
    }

    /// Writes down what shows until the translation ends, with a picture of what it shows meanwhile.
    private func ends(_ app: XCUIApplication, _ name: String) -> Bool {
        let chip = app.buttons["edit.captionsTranslateButton"], stop = app.buttons["translation.stopButton"]
        let original = "Translate"
        let start = Date()
        var last = ""
        while Date().timeIntervalSince(start) < 60 {
            let status = (try? app.element("translation.status").snapshot())?.label
            let now = status ?? "nothing said · \(chip.label)"
            if now != last {
                print("TRANSLATION \(name) at \(Int(Date().timeIntervalSince(start))) s: \(now) · Stop \(stop.exists)")
                capture("translation-\(name)-\(Int(Date().timeIntervalSince(start)))")
                last = now
            }
            if status == nil, chip.label != original { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        capture("translation-\(name)-stuck")
        if stop.exists { stop.tap() }
        return false
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
