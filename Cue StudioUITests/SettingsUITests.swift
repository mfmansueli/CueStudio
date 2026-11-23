//
//  SettingsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The five tabs, technical navigation and the boundary between Profile and Settings.
@MainActor
final class SettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFiveTabsKeepTheirOrderAndRecordKeepsSettingsSelected() {
        let app = CueApp.launch(seeded: true)
        assertTabs(app, labels: ["Scripts", "Takes", "Record", "Profile", "Settings"])
        tab(app, label: "Settings").tap()
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5))
        capture(app, name: "Settings · English")
        tab(app, label: "Record").tap()
        XCTAssertTrue(app.buttons["startRecording.skip"].exists(within: 5))
        app.buttons["sheet.closeButton"].tap()
        XCTAssertTrue(tab(app, label: "Settings").isSelected)
        XCTAssertTrue(row(app, "settings.recording").isHittable)
    }

    func testTechnicalNavigationStaysOnSettingsAndReturnsToItsRoot() {
        let app = CueApp.launch(seeded: true)
        let settings = tab(app, label: "Settings")
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        // v30: every page is pushed on the Settings stack.
        row(app, "settings.recording").tap()
        XCTAssertTrue(app.navigationBars["Recording"].exists(within: 5))
        XCTAssertTrue(settings.isSelected)
        app.navigationBars["Recording"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5))
        row(app, "settings.prompter").tap()
        XCTAssertTrue(app.navigationBars["Prompter"].exists(within: 5))
        tab(app, label: "Profile").tap()
        XCTAssertTrue(app.navigationBars["Profile"].exists(within: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Prompter"].exists(within: 5))
        app.navigationBars["Prompter"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5))
        app.scroll(to: row(app, "settings.languageRegion"))
        row(app, "settings.languageRegion").tap()
        XCTAssertTrue(app.navigationBars["Language & Region"].exists(within: 5))
        XCTAssertTrue(settings.isSelected)
        app.navigationBars["Language & Region"].buttons.firstMatch.tap()
        app.scroll(to: row(app, "settings.privacy"))
        row(app, "settings.privacy").tap()
        XCTAssertTrue(app.navigationBars["Privacy & AI data"].exists(within: 5))
        app.navigationBars["Privacy & AI data"].buttons.firstMatch.tap()
        // Back on the root: its rows further down are there to scroll to.
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5))
        app.scroll(to: row(app, "settings.restorePurchases"))
        XCTAssertTrue(row(app, "settings.restorePurchases").exists)
        XCTAssertTrue(settings.isSelected)
    }

    /// "Reset my setup" at the end of Settings, with the line saying what goes back and what stays, asks first.
    func testResetMySetupSaysWhatItDoesAndAsksFirst() {
        let app = CueApp.launch(seeded: true)
        let settings = tab(app, label: "Settings")
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let reset = app.buttons["creatorSetup.resetButton"]
        app.scrollAboveTabBar(to: reset)
        XCTAssertEqual(reset.label, "Reset my setup")
        reset.tap()
        XCTAssertTrue(app.buttons["creatorSetup.confirmResetButton"].exists(within: 5))
        dismissDialog(app)
        XCTAssertTrue(reset.exists(within: 5))
    }

    /// Search shows the rows themselves, grouped by where they live, and says so when nothing matches.
    func testSearchFindsRowsAndSaysWhenThereAreNone() {
        let app = CueApp.launch(seeded: true)
        tab(app, label: "Settings").tap()
        let field = app.textFields["settings.searchField"]
        XCTAssertTrue(field.exists(within: 10))
        field.tap()
        field.typeText("mirror")
        XCTAssertTrue(row(app, "settings.mirrorText").exists(within: 5))
        XCTAssertTrue(row(app, "settings.flipVertically").exists)
        XCTAssertFalse(row(app, "settings.recording").exists)
        app.buttons["Clear"].tap()
        field.typeText("zzzz")
        XCTAssertTrue(row(app, "settings.noResults").exists(within: 5))
    }

    /// A choice made on a page shows on its row of the root ("Front · 4K") and stays after leaving.
    func testChoicesMadeInRecordingShowOnTheirRow() {
        let app = CueApp.launch(seeded: true)
        tab(app, label: "Settings").tap()
        row(app, "settings.recording").tap()
        row(app, "settings.resolution").tap()
        app.buttons["4K"].firstMatch.tap()
        app.navigationBars["Recording"].buttons.firstMatch.tap()
        let recording = row(app, "settings.recording")
        XCTAssertTrue(recording.exists(within: 5))
        XCTAssertTrue(recording.label.contains("4K"), recording.label)
    }

    /// Speed goes from 0.2× to 2×, and Text size is a slider in points from 12 to 56 (owner's decision, 20/10/2026). The ends are reached
    /// on the same rows opened by Aa in the recorder: in the Settings tab the synthesized drag of `adjust(toNormalizedSliderPosition:)`
    /// doesn't move the sliders of this page (any of them, line spacing included).
    func testPrompterSpeedAndTextSizeSlidersReachTheirEnds() {
        let app = CueApp.launch(seeded: true)
        tab(app, label: "Settings").tap()
        row(app, "settings.prompter").tap()
        XCTAssertTrue(row(app, "settings.followVoice").exists(within: 5))
        XCTAssertTrue(row(app, "settings.prompterPreview").exists, "The Prompter page opens on its preview")
        capture(app, name: "Settings · Prompter")
        // A Settings slider answers to its row's identifier (`PrompterEntryRow` names the whole row, slider included).
        let speed = app.sliders["settings.speed"]
        app.scroll(to: speed)
        XCTAssertEqual(speed.value as? String, "1×")
        let size = app.sliders["settings.textSize"]
        app.scroll(to: size)
        XCTAssertEqual(size.value as? String, "36 pt")

        tab(app, label: "Scripts").tap()
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 10))
        record.tap()
        let display = app.buttons["prompter.displayButton"]
        XCTAssertTrue(display.exists(within: 10))
        display.tap()
        XCTAssertTrue(row(app, "settings.followVoice").exists(within: 5))
        let sheetSpeed = app.sliders["settings.speed"]
        XCTAssertTrue(sheetSpeed.exists(within: 5))
        sheetSpeed.adjust(toNormalizedSliderPosition: 0)
        // The region decides the separator ("0.2×", "0,2×").
        XCTAssertTrue(["0.2×", "0,2×"].contains(sheetSpeed.value as? String ?? ""), "\(String(describing: sheetSpeed.value))")
        sheetSpeed.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(sheetSpeed.value as? String, "2×")
        // The text size is in Aa's Text tab.
        app.segmentedControls["display.tabs"].buttons["Text"].tap()
        let sheetSize = app.sliders["settings.textSize"]
        XCTAssertTrue(sheetSize.exists(within: 5))
        sheetSize.waitUntilStill()
        sheetSize.adjust(toNormalizedSliderPosition: 0)
        XCTAssertEqual(sheetSize.value as? String, "12 pt")
        sheetSize.adjust(toNormalizedSliderPosition: 1)
        // A synthesized drag can stop a point or two short of the end.
        let largest = Int((sheetSize.value as? String ?? "").filter(\.isNumber)) ?? 0
        XCTAssertGreaterThanOrEqual(largest, 50, "\(String(describing: sheetSize.value))")
        app.buttons["display.doneButton"].tap()
    }

    /// The speed keeps the width of its widest value, so "0,2×" and "2×" leave its title and second line exactly where they were (a
    /// "1.1×" squeezed them on the owner's 18 Pro Max, 30/10/2026). Portuguese at the largest text size, where the second line has the
    /// least room.
    func testSpeedValueNeverSqueezesItsTitle() {
        let app = CueApp.launch(seeded: true, appLanguage: "pt", contentSize: "UICTContentSizeCategoryXXXL")
        let record = app.buttons["row.recordButton"].firstMatch
        XCTAssertTrue(record.exists(within: 10))
        record.tap()
        let display = app.buttons["prompter.displayButton"]
        XCTAssertTrue(display.exists(within: 10))
        display.tap()
        let speed = app.sliders["settings.speed"]
        XCTAssertTrue(speed.exists(within: 5))
        let title = app.staticTexts["Velocidade"].firstMatch
        let detail = app.staticTexts["Usada quando o Cue não está acompanhando você"].firstMatch
        XCTAssertTrue(detail.exists)
        speed.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(speed.value as? String, "2×")
        let frames = [title.frame, detail.frame]
        speed.adjust(toNormalizedSliderPosition: 0)
        XCTAssertEqual(speed.value as? String, "0,2×")
        XCTAssertEqual([title.frame, detail.frame], frames)
        capture(app, name: "Settings · Speed · pt · XXXL")
    }

    func testLongTranslationsKeepAllFiveTabsVisible() {
        let locales = [
            ("de", ["Skripte", "Takes", "Aufnehmen", "Profil", "Einstellungen"]),
            ("pt", ["Roteiros", "Takes", "Gravar", "Perfil", "Ajustes"]),
            ("it", ["Copioni", "Riprese", "Registra", "Profilo", "Impostazioni"]),
        ]
        for (language, labels) in locales {
            let app = CueApp.launch(seeded: true, appLanguage: language)
            assertTabs(app, labels: labels)
            tab(app, label: labels[4], index: 4).tap()
            XCTAssertTrue(row(app, "settings.recording").exists(within: 5))
            capture(app, name: "Settings · \(language)")
            // Everything stays reachable by scrolling, in every language.
            app.scroll(to: row(app, "settings.restorePurchases"))
            XCTAssertTrue(row(app, "settings.restorePurchases").isHittable)
            app.terminate()
        }
    }

    func testSettingsWithAccessibilityTextKeepsRowsReachable() {
        let app = CueApp.launch(seeded: true, appLanguage: "de", contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        assertTabs(app, labels: ["Skripte", "Takes", "Aufnehmen", "Profil", "Einstellungen"])
        tab(app, label: "Einstellungen", index: 4).tap()
        let language = row(app, "settings.languageRegion")
        XCTAssertTrue(app.navigationBars["Einstellungen"].exists(within: 5))
        capture(app, name: "Settings · German · Accessibility XXXL")
        app.scroll(to: language)
        XCTAssertTrue(language.isHittable)
        let restore = row(app, "settings.restorePurchases")
        app.scroll(to: restore)
        XCTAssertTrue(restore.isHittable)
        capture(app, name: "Settings · German · Accessibility XXXL · Bottom")
    }

    func testFontLicensesRemainReachableFromSettings() {
        let app = CueApp.launch(seeded: true)
        let settings = tab(app, label: "Settings")
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let acknowledgements = row(app, "settings.acknowledgements")
        app.scroll(to: acknowledgements)
        acknowledgements.tap()
        XCTAssertTrue(app.navigationBars["Acknowledgements"].exists(within: 5))
        let font = app.buttons.matching(identifier: "acknowledgements.font").firstMatch
        XCTAssertTrue(font.exists(within: 5))
        font.tap()
        XCTAssertTrue(app.descendants(matching: .any)["acknowledgements.license"].exists(within: 5))
        XCTAssertTrue(settings.isSelected)
    }

    /// The sample libraries behind the music and the effects are credited, and each one's CC0 licence is one tap away.
    func testSoundLibraryLicensesAreReachableFromSettings() {
        let app = CueApp.launch(seeded: true)
        let settings = tab(app, label: "Settings")
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let acknowledgements = row(app, "settings.acknowledgements")
        app.scroll(to: acknowledgements)
        acknowledgements.tap()
        let orchestra = app.buttons["acknowledgements.sound.vsco2"]
        app.scroll(to: orchestra)
        orchestra.tap()
        XCTAssertTrue(app.descendants(matching: .any)["acknowledgements.license"].exists(within: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'CC0 1.0 Universal'")).firstMatch.exists(within: 5))
        app.navigationBars.buttons.firstMatch.tap()
        // The effects' library is credited too.
        app.scrollAboveTabBar(to: app.buttons["acknowledgements.sound.kenney"])
    }

    /// Settings › About › Contact support (App Review Guideline 1.2): an email to Appolium Labs; with no mail app, the address is copied.
    func testContactSupportReachesTheDeveloperEvenWithoutAMailApp() {
        let app = CueApp.launch(seeded: true)
        let settings = tab(app, label: "Settings")
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        let support = row(app, "settings.contactSupport")
        app.scroll(to: support)
        support.tap()
        let copied = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Email address copied'")).firstMatch
        XCTAssertTrue(copied.exists(within: 5), "No email and no address: support can't be reached")
    }

    // MARK: - Helpers

    private func assertTabs(_ app: XCUIApplication, labels: [String]) {
        let first = tab(app, label: labels[0], index: 0)
        XCTAssertTrue(first.exists(within: 15))
        let hasBottomBar = app.cueTabBar.exists
        if hasBottomBar { XCTAssertEqual(app.cueTabBar.buttons.count, 5) }
        var previousCenter: CGFloat?
        for (index, label) in labels.enumerated() {
            let item = tab(app, label: label, index: index)
            XCTAssertEqual(item.label, label)
            XCTAssertTrue(item.isHittable)
            XCTAssertGreaterThanOrEqual(item.frame.width, 44)
            // iPad uses the existing native top bar with 36-point controls.
            XCTAssertGreaterThanOrEqual(item.frame.height, hasBottomBar ? 44 : 36)
            XCTAssertTrue(app.frame.contains(item.frame))
            if let previousCenter {
                // Liquid Glass expands accessibility frames around each item.
                XCTAssertGreaterThanOrEqual(item.frame.midX - previousCenter, 44)
            }
            previousCenter = item.frame.midX
        }
    }

    private func tab(_ app: XCUIApplication, label: String, index: Int? = nil) -> XCUIElement {
        if app.cueTabBar.exists { return app.cueTabBar.buttons[label] }
        // On iPad the native top bar exposes nested Buttons instead of a TabBar.
        let labels = ["Scripts", "Takes", "Record", "Profile", "Settings"]
        let symbols = ["doc.text", "film.stack", "", "person.crop.circle", "gearshape"]
        let symbol = symbols[index ?? labels.firstIndex(of: label) ?? 0]
        return app.buttons.matching(NSPredicate(format: "label == %@ AND identifier == %@", label, symbol)).firstMatch
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// F8 · Privacy & AI data: "Delete my Cue data" asks first (irreversible), and cancelling changes nothing.
    func testDeleteMyDataAsksForConfirmationAndCancelKeepsEverything() {
        let app = CueApp.launch(seeded: true)
        openPrivacy(app)
        let delete = row(app, "settings.deleteData")
        XCTAssertTrue(delete.exists(within: 5))
        delete.tap()
        XCTAssertTrue(app.buttons["privacy.confirmDelete"].firstMatch.exists(within: 5))
        dismissDialog(app)
        app.swipeDown()
        tab(app, label: "Scripts").tap()
        XCTAssertTrue(sampleScript(app).exists(within: 5))
    }

    /// The published privacy policy is one tap away in Settings › About and in Privacy & AI data (links that leave the app, so not tapped).
    func testThePrivacyPolicyIsLinkedFromAboutAndPrivacy() {
        let app = CueApp.launch(seeded: true)
        openPrivacy(app)
        let policy = row(app, "privacy.policyLink")
        XCTAssertTrue(policy.exists(within: 5), "Privacy & AI data has no Privacy policy")
        app.scroll(to: policy)
        XCTAssertTrue(policy.label.contains("Privacy policy"), policy.label)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row(app, "settings.privacy").exists(within: 5))
        // About is the last section: the list builds its rows only once they come on screen.
        let about = row(app, "settings.privacyPolicy")
        app.scroll(to: about)
        XCTAssertTrue(about.isHittable, "Settings › About has no Privacy policy")
    }

    /// "Help improve Cue" starts off and says it covers usage data and crash reports (owner, 09/11/2026: one clear control for both).
    func testHelpImproveCueStartsOffAndSaysItIncludesCrashReports() {
        let app = CueApp.launch(seeded: true)
        openPrivacy(app)
        let toggle = app.switches["settings.helpImprove"]
        XCTAssertTrue(toggle.exists(within: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "crash reports")).firstMatch.exists)
    }

    func testDeleteMyDataRemovesTheScripts() {
        let app = CueApp.launch(seeded: true)
        openPrivacy(app)
        row(app, "settings.deleteData").tap()
        let confirm = app.buttons["privacy.confirmDelete"].firstMatch
        XCTAssertTrue(confirm.exists(within: 5))
        confirm.tap()
        app.swipeDown()
        tab(app, label: "Scripts").tap()
        XCTAssertTrue(app.descendants(matching: .any)["empty.promptCard"].exists(within: 10))
        XCTAssertFalse(sampleScript(app).exists)
    }

    /// The system answers a confirmation with a bubble that has no Cancel: a tap outside it says no.
    private func dismissDialog(_ app: XCUIApplication) {
        let cancel = app.buttons["actionSheet.cancel"]
        if cancel.exists(within: 3) { cancel.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.85)).tap() }
    }

    private func openPrivacy(_ app: XCUIApplication) {
        let settings = tab(app, label: "Settings")
        XCTAssertTrue(settings.exists(within: 15))
        settings.tap()
        app.scroll(to: row(app, "settings.privacy"))
        row(app, "settings.privacy").tap()
    }

    private func row(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func sampleScript(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '3 morning habits'")).firstMatch
    }
}
