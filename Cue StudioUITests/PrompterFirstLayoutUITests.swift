//
//  PrompterFirstLayoutUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The prompter's first layout, with the first-use settings (22-point text, lines 1.00 apart, a 68% window, the guide at 10%): what
/// is read from the measures starts at the text's own top, so the word on the guide before the first take is the script's first
/// (`prompter.layoutProbe`, Debug only).
@MainActor
final class PrompterFirstLayoutUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheFirstLayoutReadsFromTheTextsTop() {
        let app = CueApp.launch(seeded: true, extraArguments: ["-uiTestDemoCamera", "-uiTestLayoutProbe"])
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 15))
        record.tap()
        let recordTake = app.buttons["prompter.recordButton"]
        XCTAssertTrue(recordTake.exists(within: 10))
        let probe = app.descendants(matching: .any)["prompter.layoutProbe"].firstMatch
        XCTAssertTrue(probe.exists(within: 10))
        let opened = settled(probe)
        print("PROMPTER FIRST LAYOUT opened: \(opened)")
        // The measure itself may come shifted (`top`); the word on the guide is read from the text's top.
        XCTAssertTrue(opened.hasSuffix("; guide 0; first word at 0.0"), "Selfie, before any take, with the first-use settings: \(opened)")

        // What the measure is once a take starts (the box narrows and lays the text out again): printed, for the report.
        recordTake.tap()
        print("PROMPTER FIRST LAYOUT recording: \(settled(probe))")
    }

    // MARK: - Helpers

    /// The probe once the layout settles: the same value twice, a second apart.
    private func settled(_ probe: XCUIElement) -> String {
        var value = ""
        for _ in 0..<10 {
            sleep(1)
            let now = probe.value as? String ?? ""
            if now == value, now.hasPrefix("top"), !now.hasPrefix("top none") { break }
            value = now
        }
        return value
    }
}
