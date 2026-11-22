//
//  PanelHeaderUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Canvas 2 R1 (owner, 07/11/2026): a panel's header never breaks. In English and in German (the longest words of the 20), Zoom
/// (three buttons) and Caption style (four) keep their title and subtitle on one line each, the buttons in their order; Text
/// style's scope choice sits in the subtitle's place. Each header is captured for the report.
@MainActor
final class PanelHeaderUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// One footnote line at the default text size, with room for the descenders: two lines would be over 30 pt.
    private static let oneLine: CGFloat = 24

    func testHeadersStayOnOneLineInEnglish() {
        headers(in: "en")
    }

    func testHeadersStayOnOneLineInGerman() {
        headers(in: "de")
    }

    /// Owner 17/11/2026: in Spanish «Estilo de subtítulos» goes under Restablecer, ◐, Vista previa and ✓, and the panel grows by
    /// that row (as far as the video's smallest size lets it), so the styles keep their room instead of sliding under the Home
    /// Indicator. English keeps one row and its height.
    func testCaptionStyleGrowsWhenItsTitleGoesUnderTheButtons() {
        let english = captionStyleTop(in: "en")
        let spanish = captionStyleTop(in: "es")
        XCTAssertFalse(english.stacked, "English's title should share the row with its buttons")
        XCTAssertTrue(spanish.stacked, "Spanish's title should go under its buttons, else this proves nothing")
        XCTAssertGreaterThan(english.top - spanish.top, 15, "The panel didn't grow with its header's second row")
    }

    // MARK: - Helpers

    private func assertOneLine(_ app: XCUIApplication, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let subtitle = app.staticTexts["edit.panel.subtitle"]
        XCTAssertTrue(subtitle.exists(within: 5), "\(what): no subtitle", file: file, line: line)
        XCTAssertLessThan(subtitle.frame.height, Self.oneLine, "\(what): \"\(subtitle.label)\" takes two lines", file: file, line: line)
        XCTAssertTrue(app.buttons["edit.panel.apply"].isHittable, "\(what): ✓ isn't in reach", file: file, line: line)
    }

    private func headers(in language: String) {
        let app = EditorApp.open(demo: true, arguments: ["-uiTestAppLanguage", language])
        EditorApp.tapTool(app, "zoom")
        assertOneLine(app, "\(language) Zoom")
        EditorApp.capture(app, "header-\(language)-zoom")
        app.buttons["edit.panel.apply"].tap()

        EditorApp.tapTool(app, "captions")
        let style = app.buttons["edit.captionsStyleButton"]
        XCTAssertTrue(style.exists(within: 5), "No Style in Captions")
        style.tap()
        assertOneLine(app, "\(language) Caption style")
        EditorApp.capture(app, "header-\(language)-caption-style")
        app.buttons["edit.panel.apply"].tap()

        EditorApp.tapTool(app, "text")
        EditorApp.tapTool(app, "styleAll")
        let scope = app.buttons["edit.style.scope.allTexts"]
        XCTAssertTrue(scope.exists(within: 5), "\(language): the scope isn't in Text style's header")
        XCTAssertTrue(scope.isHittable)
        XCTAssertTrue(app.buttons["edit.panel.apply"].isHittable)
        EditorApp.capture(app, "header-\(language)-text-style")
    }

    /// Caption style with Reset in its header (a style picked first if the captions wear none): where the panel's top is, and
    /// whether the title went under the buttons. Captured for the report.
    private func captionStyleTop(in language: String) -> (top: CGFloat, stacked: Bool) {
        let app = EditorApp.open(demo: true, arguments: ["-uiTestAppLanguage", language])
        EditorApp.tapTool(app, "captions")
        let style = app.buttons["edit.captionsStyleButton"]
        XCTAssertTrue(style.exists(within: 5), "\(language): no Style in Captions")
        style.tap()
        let panel = app.descendants(matching: .any)["edit.panel.captionStyle"]
        XCTAssertTrue(panel.exists(within: 5), "\(language): Caption style didn't open")
        let reset = app.buttons["edit.panel.reset"]
        if !reset.exists(within: 2) {
            let presets = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'edit.captionPreset.'"))
            XCTAssertTrue(presets.firstMatch.exists(within: 5), "\(language): no styles")
            presets.allElementsBoundByIndex.first { !$0.isSelected && $0.isHittable }?.tap()
        }
        XCTAssertTrue(reset.exists(within: 5), "\(language): no Reset in Caption style's header")
        // The layout settles (the panel grows with its header) before it is measured.
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let stacked = app.staticTexts["edit.panel.subtitle"].frame.minY > app.buttons["edit.panel.apply"].frame.maxY
        EditorApp.capture(app, "header-\(language)-caption-style-room")
        let top = panel.frame.minY
        app.terminate()
        return (top, stacked)
    }
}
