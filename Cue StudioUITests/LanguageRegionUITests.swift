//
//  LanguageRegionUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Settings › Language & Region: the app language (the iPhone's to change), the Voice Following language and the script language are
/// three settings, and changing one never changes another or translates a script.
@MainActor
final class LanguageRegionUITests: XCTestCase {
    private static let sampleTitle = "3 morning habits that changed my life"
    /// Each language with a regional variant and the variant, as the menus name them.
    private static let variantPairs = [
        ("English (United States)", "English (United Kingdom)"), ("Español (España)", "Español (México)"),
        ("Português (Brasil)", "Português (Portugal)"), ("Français (France)", "Français (Canada)"),
    ]

    override func setUp() {
        continueAfterFailure = false
    }

    /// The app language row points at the iPhone's Settings; the other two are menus that start on "Same as script" and "Auto-detect"
    /// (this test and the next), and picking one leaves the others as they were.
    func testVoiceFollowingLanguageChangesNothingElse() {
        let app = CueApp.launch(seeded: true)
        openLanguageRegion(app)
        pick("Português (Brasil)", from: "settings.voiceFollowingLanguage", in: app)

        XCTAssertTrue(row(app, "settings.voiceFollowingLanguage").label.contains("Português (Brasil)"))
        XCTAssertTrue(app.navigationBars["Language & Region"].exists)
        XCTAssertTrue(row(app, "settings.appLanguage").label.contains("iPhone Language"))
        XCTAssertTrue(row(app, "settings.scriptLanguage").label.contains("Auto-detect"))
    }

    func testScriptLanguageChangesNothingElse() {
        let app = CueApp.launch(seeded: true)
        openLanguageRegion(app)
        pick("日本語", from: "settings.scriptLanguage", in: app)

        XCTAssertTrue(row(app, "settings.scriptLanguage").label.contains("日本語"))
        XCTAssertTrue(app.navigationBars["Language & Region"].exists)
        XCTAssertTrue(row(app, "settings.voiceFollowingLanguage").label.contains("Same as script"))
    }

    /// The core case: Cue in Italian, a Portuguese script read aloud in Portuguese.
    func testItalianInterfaceWithPortugueseScriptAndVoice() {
        let app = CueApp.launch(seeded: true, appLanguage: "it")
        openLanguageRegion(app)
        XCTAssertTrue(app.navigationBars["Lingua e area geografica"].exists(within: 5))
        pick("Português (Brasil)", from: "settings.scriptLanguage", in: app)
        pick("Português (Brasil)", from: "settings.voiceFollowingLanguage", in: app)

        XCTAssertTrue(app.navigationBars["Lingua e area geografica"].exists(within: 5))
        XCTAssertTrue(row(app, "settings.appLanguage").label.contains("Italiano"))
        XCTAssertTrue(row(app, "settings.scriptLanguage").label.contains("Português (Brasil)"))
        XCTAssertTrue(row(app, "settings.voiceFollowingLanguage").label.contains("Português (Brasil)"))
    }

    // MARK: - Regional variants

    /// The script and Voice Following menus list each regional variant right below its language, both named with their region.
    func testTheMenusListEachVariantBelowItsLanguage() {
        let app = CueApp.launch(seeded: true)
        openLanguageRegion(app)
        for rowID in ["settings.scriptLanguage", "settings.voiceFollowingLanguage"] {
            row(app, rowID).tap()
            let options = Self.variantPairs.flatMap { [$0.0, $0.1] }.map { name in
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            }
            XCTAssertTrue(options[0].exists(within: 5), rowID)
            for (index, option) in options.enumerated() {
                XCTAssertTrue(option.exists, "\(rowID): \(option)")
                if index > 0 { XCTAssertGreaterThan(option.frame.minY, options[index - 1].frame.minY, "\(rowID): \(option.label)") }
            }
            // English (United States), at the top of the languages, closes the menu.
            options[0].tap()
            XCTAssertTrue(row(app, rowID).exists(within: 5))
        }
        XCTAssertTrue(row(app, "settings.scriptLanguage").label.contains("English (United States)"))
        XCTAssertTrue(row(app, "settings.voiceFollowingLanguage").label.contains("English (United States)"))
    }

    /// A variant picked for new scripts and one for Voice Following are the ones Cue opens with next time.
    func testAVariantPickedForScriptsAndVoiceFollowingSurvivesARelaunch() {
        let app = CueApp.launch(seeded: true)
        openLanguageRegion(app)
        pick("Français (Canada)", from: "settings.scriptLanguage", in: app)
        pick("English (United Kingdom)", from: "settings.voiceFollowingLanguage", in: app)
        XCTAssertTrue(row(app, "settings.scriptLanguage").label.contains("Français (Canada)"))
        app.terminate()

        let relaunched = CueApp.launch(seeded: true, extraArguments: ["-uiTestKeepsDefaults"])
        openLanguageRegion(relaunched)
        XCTAssertTrue(row(relaunched, "settings.scriptLanguage").label.contains("Français (Canada)"))
        XCTAssertTrue(row(relaunched, "settings.voiceFollowingLanguage").label.contains("English (United Kingdom)"))
        XCTAssertTrue(row(relaunched, "settings.appLanguage").label.contains("iPhone Language"))
    }

    /// The owner's case: an iPhone in Italian runs Cue in Portuguese (Brazil), new scripts are Mexico's Spanish and Voice Following listens
    /// for British English. Each row keeps its own, and the interface stays Brazil's.
    func testEachLanguageKeepsItsRoleWithRegionalVariants() {
        let app = CueApp.launch(seeded: true, appLanguage: "pt", systemLanguage: "it")
        openLanguageRegion(app)
        XCTAssertTrue(app.navigationBars["Idioma e região"].exists(within: 5))
        pick("Español (México)", from: "settings.scriptLanguage", in: app)
        pick("English (United Kingdom)", from: "settings.voiceFollowingLanguage", in: app)

        XCTAssertTrue(app.navigationBars["Idioma e região"].exists(within: 5))
        XCTAssertTrue(row(app, "settings.appLanguage").label.contains("Português (Brasil)"))
        XCTAssertTrue(row(app, "settings.scriptLanguage").label.contains("Español (México)"))
        XCTAssertTrue(row(app, "settings.voiceFollowingLanguage").label.contains("English (United Kingdom)"))
        XCTAssertTrue(app.cueTabBar.buttons["Roteiros"].exists)
        XCTAssertTrue(app.cueTabBar.buttons["Ajustes"].exists)
    }

    /// Portugal's and Britain's interfaces speak their own words from the first screen: "Guiões" and "Definições", "Personalise".
    func testRegionalInterfacesUseTheirOwnWords() {
        let portugal = CueApp.launch(seeded: true, appLanguage: "pt-PT")
        XCTAssertTrue(portugal.cueTabBar.buttons["Guiões"].exists(within: 15))
        XCTAssertTrue(portugal.cueTabBar.buttons["Definições"].exists)
        openLanguageRegion(portugal)
        XCTAssertTrue(row(portugal, "settings.appLanguage").label.contains("Português (Portugal)"))
        portugal.terminate()

        let britain = CueApp.launch(seeded: true, appLanguage: "en-GB")
        let settings = britain.cueTabBar.buttons["Settings"]
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let personalize = row(britain, "settings.personalize")
        XCTAssertTrue(personalize.exists(within: 5))
        XCTAssertTrue(personalize.label.contains("Personalise"), personalize.label)
    }

    /// Cue in Japanese with English scripts: the scripts stay in English.
    func testJapaneseInterfaceKeepsEnglishScripts() {
        let app = CueApp.launch(seeded: true, appLanguage: "ja")
        XCTAssertTrue(app.cueTabBar.buttons["台本"].exists(within: 15))
        XCTAssertTrue(app.staticTexts[Self.sampleTitle].exists(within: 5))
    }

    /// Arabic mirrors the interface, whether picked in Cue or set on the iPhone: the new-script
    /// button moves to the other side.
    func testArabicLaysTheInterfaceOutRightToLeft() {
        let launches: [() -> XCUIApplication] = [
            { CueApp.launch(seeded: true, appLanguage: "ar") },
            { CueApp.launch(seeded: true, systemLanguage: "ar") },
        ]
        for launch in launches {
            let app = launch()
            let newScript = app.buttons["scripts.newButton"]
            XCTAssertTrue(newScript.exists(within: 15))
            XCTAssertLessThan(newScript.frame.midX, app.frame.midX)
            app.terminate()
        }
    }

    /// Captions listen in the script's language; when Voice Following listens in another one, the
    /// Captions tool says so instead of disagreeing silently.
    func testCaptionsSayWhenVoiceFollowingListensInAnotherLanguage() {
        let app = CueApp.launch(seeded: true, sampleVideo: true)
        openLanguageRegion(app)
        pick("Português (Brasil)", from: "settings.voiceFollowingLanguage", in: app)

        // The tab bar folds away while a list scrolls down: bring it back.
        app.swipeDown()
        app.cueTabBar.buttons["Takes"].tap()
        let takeRow = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'takes.video.' AND label CONTAINS '3 morning habits'")
        ).firstMatch
        XCTAssertTrue(takeRow.exists(within: 5))
        takeRow.tap()
        let edit = app.buttons["review.editButton"]
        XCTAssertTrue(edit.exists(within: 5))
        edit.tap()
        // The take has no captions yet: Captions opens Auto captions, where the language is chosen.
        EditorApp.waitUntilReady(app)
        EditorApp.tapTool(app, "captions")
        let note = app.staticTexts["edit.captionsLanguageNote"]
        XCTAssertTrue(note.exists(within: 5))
        XCTAssertTrue(note.label.contains("Portuguese (Brazil)"))
        EditorApp.done(app)
        XCTAssertTrue(edit.exists(within: 5))
    }

    // MARK: - Helpers

    private func row(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func openLanguageRegion(_ app: XCUIApplication) {
        // Settings is the fifth tab in any language.
        let settings = app.cueTabBar.buttons.element(boundBy: 4)
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let page = row(app, "settings.languageRegion")
        app.scroll(to: page)
        page.tap()
        XCTAssertTrue(row(app, "settings.appLanguage").exists(within: 5))
    }

    /// Opens the menu of a language row and picks a language by its own name.
    private func pick(_ name: String, from rowID: String, in app: XCUIApplication) {
        row(app, rowID).tap()
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(option.exists(within: 5), name)
        option.tap()
    }
}
