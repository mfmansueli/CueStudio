//
//  RealPartsDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The owner's two cases for video 7, stood in for by COPIES of one of their own spoken takes ("1 · Cabeça parada", pt-BR), in memory
/// (`-uiTestRealParts`): the originals are only read. The cuts were made on the Mac from a copy and copied into Cue's Documents
/// (cue-qa-part1, cue-qa-part2, cue-qa-middle); each copy gets the reading a recording with Voice would note. Case 1: a part that stopped
/// in the middle of "Nos primeiros dez minutos, só água, janela aberta e respiração." and the next part, from that sentence. Case 2: the
/// whole take, then that sentence alone recorded again. Then Edit video, as the creator does it, and the captions of the whole edit,
/// heard again from the voice: each line's time and words show where the editor cut each take, so a repeated half sentence or a middle
/// played twice shows up as words said twice. Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_REAL_PARTS=1 scripts/test.sh device-ui
/// RealPartsDeviceUITests[/test]` (Ajustes › Desenvolvedor › Enable UI Automation).
@MainActor
final class RealPartsDeviceUITests: XCTestCase {
    private static let whole = "2AF068CA-80BB-4F61-B63C-5DC6B190E45F.mov"

    override func setUpWithError() throws {
        continueAfterFailure = true
        guard ProcessInfo.processInfo.environment["CUE_REAL_PARTS"] != nil else {
            throw XCTSkip("Only on the owner's phone, with the cuts in Documents: TEST_RUNNER_CUE_REAL_PARTS=1")
        }
        executionTimeAllowance = 900
    }

    /// Case 1: stopped inside a sentence, the next part from its start: the half sentence said twice is cut once.
    func testAStopMidSentenceThenTheNextPart() {
        let app = open("Documents/cue-qa-part1.mov@|aberta e respiração@11.4;Documents/cue-qa-part2.mov@Nos primeiros|@17.533", "case 1")
        edit(app, "case 1")
    }

    /// Case 2: the whole take, then only its middle sentence again: the whole take plays around it, the sentence once.
    func testAWholeTakeThenOnlyItsMiddle() {
        let app = open("\(Self.whole)@|@25.335;Documents/cue-qa-middle.mov@Nos primeiros|Parece pouco@5.9", "case 2")
        edit(app, "case 2")
    }

    // MARK: - Steps

    /// Cue in pt-BR with the video in parts, Takes › its card › Edit video › its review's Edit video › Before you edit › Edit video.
    private func open(_ parts: String, _ step: String) -> XCUIApplication {
        let app = CueApp.launch(seeded: true, appLanguage: "pt-BR", extraArguments: ["-uiTestRealParts", Self.whole, parts])
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 20), "no Takes tab")
        takes.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.' AND label CONTAINS 'Cabeça parada'")).firstMatch
        XCTAssertTrue(card.exists(within: 15), "\(step): the video in parts isn't in Takes")
        say("\(step) · the card: '\(card.label)'")
        shot(app, "\(step) · Takes")
        card.press(forDuration: 1.2)
        let menuEdit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Editar'")).firstMatch
        if menuEdit.exists(within: 5) { menuEdit.tap() } else { app.swipeDown(); card.tap() }
        let reviewEdit = app.buttons["review.editVideoButton"]
        if reviewEdit.waitForHittable(timeout: 10) {
            say("\(step) · the review's button: '\(reviewEdit.label)'")
            shot(app, "\(step) · the review")
            reviewEdit.tap()
        }
        let sheet = app.element("beforeYouEdit.sheet")
        XCTAssertTrue(sheet.exists(within: 15), "\(step): no Before you edit")
        for index in 0..<6 {
            let row = app.element("beforeYouEdit.row.\(index)")
            guard row.exists else { break }
            say("\(step) · Before you edit row \(index): '\(row.label)'")
        }
        // TEST_RUNNER_CUE_REAL_PARTS_KEEP_PAUSES=1: Cut long pauses off, to tell what the pieces keep from what the pause cut takes.
        if ProcessInfo.processInfo.environment["CUE_REAL_PARTS_KEEP_PAUSES"] != nil {
            let cut = app.switches["beforeYouEdit.cutPauses"].firstMatch
            if cut.exists(within: 5), (cut.value as? String) == "1" { cut.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
            say("\(step) · Cut long pauses: \(cut.exists ? String(describing: cut.value ?? "-") : "no switch")")
        }
        say("\(step) · Before you edit says: \(words(app).joined(separator: " "))")
        shot(app, "\(step) · Before you edit")
        let edit = app.buttons["beforeYouEdit.edit"]
        XCTAssertTrue(edit.waitForHittable(timeout: 10), "\(step): no Edit video in Before you edit")
        edit.tap()
        return app
    }

    /// The editor on the parts: its length, what it says, then the captions of the whole edit heard from the voice, line by line.
    private func edit(_ app: XCUIApplication, _ step: String) {
        let opened = Date()
        EditorApp.waitUntilReady(app)
        say("\(step) · editor ready \(String(format: "%.1f", Date().timeIntervalSince(opened))) s · length \(EditorApp.length(app))")
        for _ in 0..<10 {
            if let toast = label(app, "toast") { say("\(step) · the editor says '\(toast)'") }
            Thread.sleep(forTimeInterval: 1.5)
        }
        shot(app, "\(step) · the editor on the parts")
        let flow = CreatorWorkflow("real-parts-\(step)", app: app)
        flow.tool("captions")
        let make = app.buttons["edit.captionsMakeButton"]
        if make.exists(within: 5) { flow.tap(make, "Make captions") }
        XCTAssertTrue(app.descendants(matching: .any)["edit.captionLine.0"].exists(within: 120), "\(step): no captions in 2 minutes")
        Thread.sleep(forTimeInterval: 2)
        var index = 0
        while index < 60, let line = label(app, "edit.captionLine.\(index)") {
            say("\(step) · caption \(index): \(line)")
            index += 1
        }
        say("\(step) · length after captions \(EditorApp.length(app))")
        shot(app, "\(step) · the captions")
    }

    // MARK: - What the screen says

    /// The label of the first element with `identifier`, from one snapshot of the screen; nil when none is there.
    private func label(_ app: XCUIApplication, _ identifier: String) -> String? {
        func find(_ node: XCUIElementSnapshot) -> String? {
            node.identifier == identifier ? node.label : node.children.lazy.compactMap(find).first
        }
        return (try? app.snapshot()).flatMap(find)
    }

    /// Every text and button label on screen, from one snapshot.
    private func words(_ app: XCUIApplication) -> [String] {
        guard let root = try? app.snapshot() else { return [] }
        var found: [String] = []
        func walk(_ node: XCUIElementSnapshot) {
            if [.staticText, .button].contains(node.elementType), !node.label.isEmpty, root.frame.intersects(node.frame) {
                found.append("'\(node.label)'")
            }
            node.children.forEach(walk)
        }
        walk(root)
        return found
    }

    nonisolated private func say(_ text: String) {
        print("REAL PARTS · \(text)")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + " hierarchy"
        tree.lifetime = .keepAlways
        add(tree)
    }
}
