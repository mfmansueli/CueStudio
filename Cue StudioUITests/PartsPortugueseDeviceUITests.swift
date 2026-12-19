//
//  PartsPortugueseDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// The owner's two cases for video 7, on a real camera, with Cue in Portuguese (pt-BR) and a Portuguese script about as long as a real one
/// (in memory: nothing stays on the phone). Case 1: a take stopped in the middle of a sentence, then the next part. Case 2 (decision F):
/// a whole take of the script, then only its middle again, the text moved there by the finger: the newer take plays there and the whole
/// one around it in two pieces (`TakeParts.redoneMiddles`), through Takes, Before you edit and the editor. Steady: the voice of Voice
/// Following would have to come from outside the phone. Every screen is photographed with its words in the log ("PARTS PT · …").
/// Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_PARTS_QA=1 scripts/test.sh device-ui PartsPortugueseDeviceUITests[/test]` (Ajustes ›
/// Desenvolvedor › Enable UI Automation).
@MainActor
final class PartsPortugueseDeviceUITests: XCTestCase {
    private static let paragraphs = [
        "Vou ser sincero com você. Três hábitos pequenos mudaram completamente as minhas manhãs, e nenhum deles leva mais de cinco minutos.",
        "Primeiro: eu não pego no celular nos primeiros vinte minutos do dia. Nada de e-mail, nada de rede social. Só água e luz do sol.",
        "Segundo: eu escrevo uma coisa só. Não é uma lista de tarefas. É uma coisa que faria o meu dia valer a pena.",
        "Terceiro: eu me mexo antes do café. Dez agachamentos, uma volta no quarteirão, qualquer coisa que acorde o corpo.",
        "Parece pouco, mas depois de um mês eu acordo com mais energia e menos pressa. E se eu esquecer um dia, tudo bem.",
        "O que conta é voltar no dia seguinte, sem culpa. Testa amanhã e me conta nos comentários como foi.",
    ]

    /// The index of the first word of paragraph `index`, as the prompter counts the script's words.
    private static func firstWord(of index: Int) -> Int {
        paragraphs.prefix(index).reduce(0) { $0 + $1.split(whereSeparator: \.isWhitespace).count }
    }

    override func setUpWithError() throws {
        continueAfterFailure = true
        guard ProcessInfo.processInfo.environment["CUE_PARTS_QA"] != nil else {
            throw XCTSkip("Only on a phone whose owner agreed: TEST_RUNNER_CUE_PARTS_QA=1")
        }
        executionTimeAllowance = 900
    }

    // MARK: - Case 2: a whole take, then only its middle

    func testAWholeTakeThenOnlyItsMiddle() {
        let app = openRecorderOnAPortugueseScript()
        // Take 1: the whole script, to its end.
        recordToTheEnd(app, "take 1, the whole script")
        describeScreen(app, "case 2 · the whole take's review")
        app.buttons["review.backButton"].tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "no camera after the whole take's review")
        describeCamera(app, "case 2 · the camera after the whole take")
        // The finger moves the text to the middle: "Segundo: …" (paragraph 3) on the guide.
        let start = Self.firstWord(of: 2)
        moveText(app, toWord: start)
        describeCamera(app, "case 2 · the text moved to the middle")
        // Take 2: paragraphs 3 and 4 only, stopped before paragraph 5.
        let stopAt = Self.firstWord(of: 4) - 1
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 20), "take 2 didn't start")
        describeCamera(app, "case 2 · recording only the middle")
        let deadline = Date().addingTimeInterval(120)
        while guideWord(app) < stopAt, Date() < deadline, !app.buttons["review.backButton"].exists { Thread.sleep(forTimeInterval: 0.3) }
        say("case 2 · stopping the middle at word \(guideWord(app)) (asked \(stopAt), started \(start))")
        stop(app)
        describeCamera(app, "case 2 · the camera after the middle")
        let toast = app.staticTexts.matching(identifier: "toast").firstMatch
        say("case 2 · toast '\(toast.exists ? toast.label : "-")'")
        // Takes: the video's card and its menu.
        openTakes(app)
        describeScreen(app, "case 2 · Takes")
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'takes.video.'")).firstMatch
        XCTAssertTrue(card.exists(within: 10), "no video in Takes")
        say("case 2 · the card: '\(card.label)'")
        card.press(forDuration: 1.2)
        describeScreen(app, "case 2 · the card's menu")
        let menuEdit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Editar'")).firstMatch
        if menuEdit.exists(within: 5) {
            say("case 2 · the menu's '\(menuEdit.label)'")
            menuEdit.tap()
        } else {
            say("case 2 · no Editar in the menu: the card")
            app.swipeDown()
            card.tap()
        }
        // A video in parts not put together opens on its review, whose Edit video puts them together (TakesViewModel.open).
        let reviewEdit = app.buttons["review.editVideoButton"]
        if reviewEdit.waitForHittable(timeout: 10) {
            describeScreen(app, "case 2 · the review Takes opened")
            say("case 2 · the review's button: '\(reviewEdit.label)'")
            reviewEdit.tap()
        }
        editFromBeforeYouEdit(app, "case 2")
    }

    // MARK: - Case 1: a stop in the middle of a sentence, then the next part

    func testAStopMidSentenceThenTheNextPart() {
        let app = openRecorderOnAPortugueseScript()
        // Part 1: stopped inside paragraph 2's second sentence ("Nada de e-mail, …").
        let mid = Self.firstWord(of: 1) + 15
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 20), "part 1 didn't start")
        let deadline = Date().addingTimeInterval(90)
        while guideWord(app) < mid, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        say("case 1 · stopping part 1 at word \(guideWord(app)) (asked \(mid))")
        stop(app)
        describeCamera(app, "case 1 · after part 1")
        say("case 1 · the next part waits at word \(guideWord(app)) (paragraph 2 starts at \(Self.firstWord(of: 1)))")
        // The next part, to the script's end.
        recordToTheEnd(app, "case 1 · part 2, to the end")
        describeScreen(app, "case 1 · the last part's review")
        app.buttons["review.backButton"].tap()
        let done = app.buttons["prompter.continuation.done"]
        XCTAssertTrue(done.waitForHittable(timeout: 15), "nothing offers Done · Edit video once every part is in")
        describeCamera(app, "case 1 · every part in")
        done.tap()
        editFromBeforeYouEdit(app, "case 1")
    }

    // MARK: - Steps

    /// Cue in pt-BR, a new script brought in by Import › Paste (typed), its page, Record; Steady, no countdown.
    private func openRecorderOnAPortugueseScript() -> XCUIApplication {
        let app = CueApp.launch(seeded: false, appLanguage: "pt-BR", extraArguments: ["-uiTestPrompterProbe", "-uiTestLayoutProbe"])
        let new = app.buttons["scripts.newButton"]
        XCTAssertTrue(new.waitForHittable(timeout: 20), "no New script")
        new.tap()
        let importButton = app.buttons["newScript.import"]
        XCTAssertTrue(importButton.waitForHittable(timeout: 5), "no Import in New script")
        importButton.tap()
        let editor = app.textViews["import.editor"].exists(within: 5) ? app.textViews["import.editor"] : app.textViews.firstMatch
        XCTAssertTrue(editor.exists(within: 5), "no text box in Import")
        editor.tap()
        let wanted = Self.paragraphs.joined(separator: "\n")
        editor.typeText(wanted)
        let typed = editor.value as? String ?? ""
        say("script typed: \(typed.split(whereSeparator: \.isWhitespace).count) words (asked \(wanted.split(whereSeparator: \.isWhitespace).count))"
            + (typed == wanted ? ", as written" : ", differs: '\(typed)'"))
        describeScreen(app, "import")
        app.buttons["import.use"].tap()
        let record = app.buttons["detail.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 15), "Import didn't open the script's page")
        describeScreen(app, "the script's page")
        record.tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 20), "the recorder didn't open")
        setCountdownOff(app)
        let steady = app.descendants(matching: .any)["prompter.scrollMode"].firstMatch.buttons.element(boundBy: 1)
        if steady.waitForHittable(timeout: 3), !steady.isSelected { steady.tap() }
        say("reading mode: '\(steady.label)' selected \(steady.isSelected)")
        describeCamera(app, "the camera, first look")
        return app
    }

    /// Record until the take reaches the script's end and opens its review (Stop anyway when the length goal asks, Pick left for its review).
    private func recordToTheEnd(_ app: XCUIApplication, _ step: String) {
        let started = Date()
        app.buttons["prompter.recordButton"].tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 20), "\(step): the take didn't start")
        Thread.sleep(forTimeInterval: 3)
        describeCamera(app, "\(step) · recording")
        let back = app.buttons["review.backButton"]
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        var warned = false
        while Date().timeIntervalSince(started) < 240, !back.exists {
            if stopAnyway.exists {
                if !warned { describeCamera(app, "\(step) · the length warning") }
                warned = true
                stopAnyway.tap()
            }
            if app.element("pick.sheet").exists {
                describeScreen(app, "\(step) · Pick your best take")
                let use = app.buttons["pick.use"]
                if use.waitForHittable(timeout: 5) { use.tap() }
            }
            _ = back.waitForExistence(timeout: 2)
        }
        say("\(step): reached its review after \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
        XCTAssertTrue(back.waitForHittable(timeout: 10), "\(step): never reached the script's end")
    }

    /// Stop (Stop anyway if asked); a part stays on the camera, a take that ends otherwise opens its review.
    private func stop(_ app: XCUIApplication) {
        let record = app.buttons["prompter.recordButton"]
        if !record.isHittable { app.element("prompter.showControlsArea").tap() }
        record.tap()
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if stopAnyway.exists(within: 2) {
            describeCamera(app, "the length warning on Stop")
            stopAnyway.tap()
        }
        let part = app.element("prompter.continuation")
        let review = app.buttons["review.backButton"]
        let deadline = Date().addingTimeInterval(20)
        while !part.exists, !review.exists, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        say("after Stop: \(part.exists ? "the camera, with its card" : review.exists ? "the take's review" : "neither card nor review")")
    }

    /// Before you edit (from the camera's Done or Takes' Edit video), its rows, then the editor on the parts.
    private func editFromBeforeYouEdit(_ app: XCUIApplication, _ step: String) {
        let sheet = app.element("beforeYouEdit.sheet")
        if sheet.exists(within: 15) {
            describeScreen(app, "\(step) · Before you edit")
            for index in 0..<6 {
                let row = app.element("beforeYouEdit.row.\(index)")
                guard row.exists else { break }
                say("\(step) · Before you edit row \(index): '\(row.label)'")
            }
            let edit = app.buttons["beforeYouEdit.edit"]
            XCTAssertTrue(edit.waitForHittable(timeout: 10), "\(step): no Edit video in Before you edit")
            say("\(step) · the sheet's button: '\(edit.label)'")
            edit.tap()
        } else {
            describeScreen(app, "\(step) · no Before you edit")
            XCTFail("\(step): Edit video didn't open Before you edit")
        }
        let opening = Date()
        // Read from one snapshot: the card goes as the editor gets ready, and an element read after it went fails the test.
        let card = Date().addingTimeInterval(5)
        var cardLabel: String?
        while cardLabel == nil, Date() < card {
            cardLabel = label(app, "edit.opening")
            if cardLabel == nil { Thread.sleep(forTimeInterval: 0.2) }
        }
        if let cardLabel {
            say("\(step) · the editor's opening card: '\(cardLabel)'")
            shot(app, "\(step) · the editor opening")
        }
        EditorApp.waitUntilReady(app)
        say("\(step) · editor ready \(String(format: "%.1f", Date().timeIntervalSince(opening))) s · length \(EditorApp.length(app))")
        for _ in 0..<12 {
            if let toast = label(app, "toast") { say("\(step) · the editor says '\(toast)'") }
            Thread.sleep(forTimeInterval: 2)
        }
        describeScreen(app, "\(step) · the editor on the parts")
    }

    // MARK: - The camera's controls

    /// Moves the text with the finger until word `wanted` is on the guide (it may land a few words past).
    private func moveText(_ app: XCUIApplication, toWord wanted: Int) {
        let text = app.element("prompter.text")
        XCTAssertTrue(text.exists(within: 5), "no text to move")
        for _ in 0..<30 where guideWord(app) < wanted {
            let left = wanted - guideWord(app)
            let start = text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let end = start.withOffset(CGVector(dx: 0, dy: left > 12 ? -140 : -45))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: 300, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.6)
        }
        say("the text moved to word \(guideWord(app)) (asked \(wanted))")
    }

    /// The word on the guide (`prompter.layoutProbe`: "top …; guide N; first word at …").
    private func guideWord(_ app: XCUIApplication) -> Int {
        let probe = app.descendants(matching: .any)["prompter.layoutProbe"]
        guard probe.exists, let value = probe.value as? String, let range = value.range(of: "guide ") else { return -1 }
        return Int(value[range.upperBound...].prefix { $0.isNumber }) ?? -1
    }

    private func setCountdownOff(_ app: XCUIApplication) {
        let more = app.buttons["prompter.moreButton"]
        guard more.waitForHittable(timeout: 10) else { return say("no •••") }
        more.tap()
        let off = app.buttons["Desligado"].firstMatch
        if !off.exists(within: 3) {
            let countdown = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Contagem'")).firstMatch
            if countdown.exists(within: 3) { countdown.tap() }
        }
        if off.exists(within: 3) { off.tap() } else { say("no Desligado in the countdown") }
        _ = app.buttons["prompter.recordButton"].waitForHittable(timeout: 5)
    }

    private func openTakes(_ app: XCUIApplication) {
        let close = app.buttons["prompter.closeButton"]
        if !close.isHittable { app.element("prompter.showControlsArea").tap() }
        XCTAssertTrue(close.waitForHittable(timeout: 10), "no way out of the camera")
        close.tap()
        if app.pageBackButton.waitForHittable(timeout: 5) { app.pageBackButton.tap() }
        let takes = app.cueTabs["Takes"]
        XCTAssertTrue(takes.exists(within: 10), "no Takes tab")
        takes.tap()
        sleep(2)
    }

    // MARK: - What the screen says

    private func describeCamera(_ app: XCUIApplication, _ step: String) {
        let card = app.element("prompter.continuation")
        let title = app.element("prompter.recordingTitle")
        var buttons: [String] = []
        func walk(_ node: XCUIElementSnapshot) {
            if node.elementType == .button, node.identifier.hasPrefix("prompter.continuation.") {
                buttons.append("\(node.identifier.replacingOccurrences(of: "prompter.continuation.", with: ""))='\(node.label)'")
            }
            node.children.forEach(walk)
        }
        if let root = try? app.snapshot() { walk(root) }
        say("\(step): card '\(card.exists ? card.label : "-")' \(buttons.joined(separator: " ")) · title '\(title.exists ? title.label : "-")'"
            + " · guide word \(guideWord(app))")
        describeScreen(app, step)
    }

    /// A photo, the tree, and every word on screen (texts and buttons), for the language check.
    private func describeScreen(_ app: XCUIApplication, _ step: String) {
        shot(app, step)
        // One snapshot of the tree: element by element, a screen that changes meanwhile fails the query.
        guard let root = try? app.snapshot() else { return say("\(step) · no snapshot") }
        let screen = root.frame
        var words: [String] = []
        func walk(_ node: XCUIElementSnapshot) {
            if [.staticText, .button].contains(node.elementType), !node.label.isEmpty, !node.frame.isEmpty, screen.intersects(node.frame) {
                words.append("'\(node.label)'")
            }
            node.children.forEach(walk)
        }
        walk(root)
        say("\(step) · on screen: " + words.joined(separator: " "))
    }

    /// The label of the first element with `identifier`, from one snapshot of the screen; nil when none is there.
    private func label(_ app: XCUIApplication, _ identifier: String) -> String? {
        func find(_ node: XCUIElementSnapshot) -> String? {
            node.identifier == identifier ? node.label : node.children.lazy.compactMap(find).first
        }
        return (try? app.snapshot()).flatMap(find)
    }

    nonisolated private func say(_ text: String) {
        print("PARTS PT · \(text)")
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
