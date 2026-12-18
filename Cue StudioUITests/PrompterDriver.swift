//
//  PrompterDriver.swift
//  Cue StudioUITests
//

import XCTest

/// Drives the recorder as a creator does and checks, after every step, that it still answers: the invisible probe
/// (`-uiTestPrompterProbe`, `PrompterProbe`) is read and must give a fresh beat within `answerTime`, the text must move while it plays and stand
/// still when it doesn't, and its layout must stop reporting itself once nothing changes (a layout loop froze the prompter on 17/12/2026).
@MainActor
struct PrompterDriver {
    let app: XCUIApplication
    /// Every step's answer time, for the log.
    private(set) var timings: [(step: String, seconds: Double)] = []
    /// Called with a name once a take records and the sheet has gathered (a test attaches a picture of the screen).
    var takesPicture: ((String) -> Void)?
    /// The longest stall the probe saw (`PrompterProbe.stall`), for the log.
    private(set) var worstStall: Double = 0

    /// The screen answers within this (a fresh beat read through XCTest's accessibility trip).
    static let answerTime: TimeInterval = 2
    /// Layout reports allowed while nothing changes for `stillTime`: a measure or two settling, never a loop.
    static let quietLayoutReports = 6
    static let stillTime: TimeInterval = 1.5

    /// What the probe said.
    struct Reading {
        let fields: [String: String]
        var beat: Double { Double(fields["beat"] ?? "") ?? -1 }
        var stall: Double { Double(fields["stall"] ?? "") ?? 0 }
        var isReviewing: Bool { fields["review"] == "1" }
        var offset: Double { Double(fields["offset"] ?? "") ?? -1 }
        var end: Double { Double(fields["end"] ?? "") ?? -1 }
        var layout: Int { Int(fields["layout"] ?? "") ?? -1 }
        var links: Int { Int(fields["links"] ?? "") ?? -1 }
        var isPlaying: Bool { fields["playing"] == "1" }
        var isRecording: Bool { fields["recording"] == "1" }
        var countdown: Int? { fields["countdown"].flatMap(Int.init) }
        var placed: String { fields["placed"] ?? "-" }
    }

    // MARK: - Opening

    /// The recorder on `script` (from its page), with the stand-in camera in the Simulator.
    static func openRecorder(
        script: String = "3 morning habits that changed my life", look: String? = nil, contentSize: String? = nil, animations: Bool = false,
        extra: [String] = []
    ) -> PrompterDriver {
        var arguments = ["-uiTestPrompterProbe"] + extra
        #if targetEnvironment(simulator)
        arguments.append("-uiTestDemoCamera")
        #endif
        if let look { arguments += ["-uiTestPrompterLook", look] }
        let app = CueApp.launch(seeded: true, contentSize: contentSize, animations: animations, extraArguments: arguments)
        app.openScriptPage(titled: script)
        app.buttons["detail.recordButton"].tap()
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "the recorder didn't open")
        return PrompterDriver(app: app)
    }

    var probe: XCUIElement { app.descendants(matching: .any)["prompter.probe"] }

    // MARK: - Answering

    /// Reads the probe: its label comes from the main thread (refreshed four times a second, and read through accessibility, which the
    /// main thread answers). The screen answers when the read is quick and the beat is fresh; fails when either took longer than `answerTime`.
    @discardableResult
    mutating func read(_ step: String, file: StaticString = #filePath, line: UInt = #line) -> Reading {
        XCTAssertTrue(probe.exists(within: 10), "\(step): no probe (a sheet or the review over the recorder?)", file: file, line: line)
        // A beat from after this step began: it says what the screen is now, and how long it took to say it.
        let asked = ProcessInfo.processInfo.systemUptime
        let start = Date()
        var reading = Self.parse(probe.label)
        while reading.beat < asked, Date().timeIntervalSince(start) < 10 {
            Thread.sleep(forTimeInterval: 0.05)
            reading = Self.parse(probe.label)
        }
        let seconds = Date().timeIntervalSince(start)
        timings.append((step, seconds))
        XCTAssertGreaterThanOrEqual(reading.beat, asked, "\(step): the screen never answered", file: file, line: line)
        // XCTest's own trip is in `seconds` (information only, unless the screen didn't answer at all); the stall is the main thread's.
        if seconds > Self.answerTime { print("PROMPTER · \(step): reading took \(String(format: "%.2f", seconds)) s (XCTest's trip included)") }
        XCTAssertLessThan(reading.stall, Self.answerTime, "\(step): the main thread stalled \(reading.stall) s since the recorder opened", file: file, line: line)
        worstStall = max(worstStall, reading.stall)
        return reading
    }

    static func parse(_ label: String) -> Reading {
        var fields: [String: String] = [:]
        for pair in label.split(separator: " ") {
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 { fields[parts[0]] = parts[1] }
        }
        return Reading(fields: fields)
    }

    /// Nothing plays: the text stays where it is and its layout goes quiet (no loop).
    mutating func expectStill(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let first = read("\(step) · still 1", file: file, line: line)
        Thread.sleep(forTimeInterval: Self.stillTime)
        let second = read("\(step) · still 2", file: file, line: line)
        XCTAssertFalse(second.isPlaying, "\(step): the text plays", file: file, line: line)
        XCTAssertEqual(first.offset, second.offset, accuracy: 0.6, "\(step): the text moved by itself", file: file, line: line)
        XCTAssertLessThanOrEqual(
            second.layout - first.layout, Self.quietLayoutReports, "\(step): the layout keeps reporting itself (a loop)", file: file, line: line
        )
        XCTAssertEqual(second.links, 0, "\(step): a display link runs while nothing plays", file: file, line: line)
    }

    /// The text plays and moves on.
    mutating func expectMoving(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let first = read("\(step) · moving 1", file: file, line: line)
        Thread.sleep(forTimeInterval: 2)
        let second = read("\(step) · moving 2", file: file, line: line)
        XCTAssertTrue(second.isPlaying, "\(step): the text doesn't play", file: file, line: line)
        XCTAssertGreaterThan(second.offset, first.offset + 3, "\(step): the text stands still while it plays", file: file, line: line)
        XCTAssertLessThanOrEqual(second.links, 1, "\(step): more than one display link", file: file, line: line)
    }

    // MARK: - The recorder's controls

    /// The countdown in ••• (Off, 3 s, 5 s, 10 s).
    mutating func setCountdown(_ label: String) {
        let more = app.buttons["prompter.moreButton"]
        XCTAssertTrue(more.waitForHittable(timeout: 10), "no •••")
        more.tap()
        // The choices sit in ••• itself, or behind a Countdown item.
        let option = app.buttons[label].firstMatch
        if !option.exists(within: 3) {
            let countdown = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Countdown'")).firstMatch
            XCTAssertTrue(countdown.exists(within: 5), "no Countdown in •••\n\(app.debugDescription)")
            countdown.tap()
        }
        XCTAssertTrue(option.exists(within: 5), "no \(label) in Countdown")
        option.tap()
        // The menu closes by itself; a second tap outside it would land on the camera.
        _ = app.buttons["prompter.recordButton"].waitForHittable(timeout: 5)
    }

    /// Where the control sheet starts (its chevron), from the top of the screen.
    var sheetTop: CGFloat {
        let handle = app.element("prompter.sheetHandle")
        return handle.exists ? handle.frame.minY : 0
    }

    /// The control sheet's height now.
    var sheetHeight: CGFloat {
        let sheet = app.element("prompter.controlSheet")
        return sheet.exists ? sheet.frame.height : 0
    }

    /// Record, through the countdown (each second answered and counting down), until the take records and its text moves; the sheet
    /// gathers into its row. `seconds` of the take, then Stop and the review.
    mutating func recordAPart(
        _ step: String, seconds: UInt32 = 5, moves: Bool = true, file: StaticString = #filePath, line: UInt = #line
    ) {
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.waitForHittable(timeout: 10), "\(step): no Record", file: file, line: line)
        let sheetBefore = sheetHeight
        // The reading controls (Voice | Steady and the rest) are in the sheet before the take and folded away while it records.
        let readingControls = app.element("prompter.scrollMode")
        XCTAssertTrue(readingControls.isHittable, "\(step): the reading controls aren't out before the take", file: file, line: line)
        record.tap()
        var lastCount = Int.max
        let deadline = Date().addingTimeInterval(20)
        var reading = read("\(step) · record tapped", file: file, line: line)
        while !reading.isRecording, Date() < deadline {
            if let count = reading.countdown {
                XCTAssertLessThanOrEqual(count, lastCount, "\(step): the countdown went back up", file: file, line: line)
                lastCount = count
            }
            Thread.sleep(forTimeInterval: 0.4)
            reading = read("\(step) · counting \(reading.countdown.map(String.init) ?? "-")", file: file, line: line)
        }
        XCTAssertTrue(reading.isRecording, "\(step): the take never started (stuck at \(lastCount))", file: file, line: line)
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 10), "\(step): no REC", file: file, line: line)
        // The sheet gathers into one row as the take starts (0.8 s), and stays so.
        Thread.sleep(forTimeInterval: 1)
        let sheetRecording = sheetHeight
        print("PROMPTER · \(step): sheet \(Int(sheetBefore)) → \(Int(sheetRecording)) pt as the take records")
        takesPicture?("\(step) recording, sheet \(Int(sheetBefore)) → \(Int(sheetRecording)) pt")
        // The sheet's frame is the controls laid out whole (only clipped) on an iPhone, so what proves the fold is the reading controls gone
        // from under the finger (and the picture).
        XCTAssertFalse(readingControls.isHittable, "\(step): the sheet didn't gather (the reading controls are still out)", file: file, line: line)
        // A take that reaches the script's end ends by itself, into its review: from here on that is an answer too.
        if endedByItself() { return }
        if moves {
            let first = read("\(step) · recording · moving 1", file: file, line: line)
            Thread.sleep(forTimeInterval: 2)
            if endedByItself() { return }
            let second = read("\(step) · recording · moving 2", file: file, line: line)
            let atTheEnd = second.end > 0 && second.offset >= second.end - 1
            XCTAssertTrue(second.isPlaying || atTheEnd, "\(step): the text doesn't play", file: file, line: line)
            XCTAssertTrue(second.offset > first.offset + 3 || atTheEnd, "\(step): the text stands still while it plays", file: file, line: line)
            XCTAssertLessThanOrEqual(second.links, 1, "\(step): more than one display link", file: file, line: line)
        } else {
            // Voice Following with nobody speaking: the text waits for the first word, and nothing loops meanwhile.
            let first = read("\(step) · waits 1", file: file, line: line)
            Thread.sleep(forTimeInterval: Self.stillTime)
            let second = read("\(step) · waits 2", file: file, line: line)
            XCTAssertEqual(first.offset, second.offset, accuracy: 0.6, "\(step): the text moved with nobody speaking", file: file, line: line)
            XCTAssertLessThanOrEqual(second.layout - first.layout, Self.quietLayoutReports, "\(step): the layout loops", file: file, line: line)
        }
        let until = Date().addingTimeInterval(TimeInterval(seconds))
        while Date() < until {
            if endedByItself() { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        if endedByItself() { return }
        stopTake(step, file: file, line: line)
    }

    /// The take ended by itself (the text reached the script's end): its review, or Pick your best take, which is left for the review.
    func endedByItself() -> Bool {
        guard app.buttons["review.backButton"].exists || app.element("pick.sheet").exists else { return false }
        leaveThePick()
        XCTAssertTrue(app.buttons["review.backButton"].waitForHittable(timeout: 20), "no review after the take that ended by itself")
        return true
    }

    /// Stop (and Stop anyway), then the review; a second whole take opens Pick your best take first, where the newest is used. A take
    /// stopped mid-script is a part: it stays in the camera, under its line ("Part 1 is in."), with no review (`PartsInCamera`).
    mutating func stopTake(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let record = app.buttons["prompter.recordButton"]
        // The compact bar: a tap on the picture brings Stop back if it folded.
        if !record.isHittable { app.element("prompter.showControlsArea").tap() }
        record.tap()
        let stopAnyway = app.buttons["prompter.stopAnywayButton"]
        if stopAnyway.exists(within: 2) { stopAnyway.tap() }
        let review = app.buttons["review.backButton"]
        let pick = app.element("pick.sheet")
        let part = app.element("prompter.continuation")
        let stopped = Date()
        let deadline = stopped.addingTimeInterval(20)
        // A take that read nothing (Voice with nobody speaking) is no part: the camera simply comes back, without a line.
        func backInTheCamera() -> Bool { Date().timeIntervalSince(stopped) > 5 && app.element("prompter.scrollMode").isHittable }
        while !review.exists, !pick.exists, !part.exists, !backInTheCamera(), Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        if !review.exists, !pick.exists, part.exists || backInTheCamera() {
            XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "\(step): no camera after the part", file: file, line: line)
            return
        }
        leaveThePick()
        XCTAssertTrue(review.waitForHittable(timeout: 20), "\(step): no review after the take", file: file, line: line)
    }

    /// Pick your best take (two whole takes of the script): the take it suggests, then its review.
    func leaveThePick() {
        guard app.element("pick.sheet").exists else { return }
        let use = app.buttons["pick.use"]
        if use.waitForHittable(timeout: 5) { use.tap() }
    }

    /// From the review back to the camera (‹), the text where the take stopped; a part already left the camera there.
    mutating func backFromReview(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let back = app.buttons["review.backButton"]
        if back.exists { back.tap() }
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "\(step): no camera after ‹", file: file, line: line)
        expectStill("\(step) · back", file: file, line: line)
    }

    /// Retake from the review, or Redo this part on the camera's line after a part.
    mutating func retake(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let retake = app.buttons["review.retakeButton"]
        if retake.exists { retake.tap() } else { app.buttons["prompter.continuation.redo"].tap() }
        XCTAssertTrue(app.buttons["prompter.recordButton"].waitForHittable(timeout: 15), "\(step): no camera after Retake", file: file, line: line)
        expectStill("\(step) · retake", file: file, line: line)
    }

    /// Play without recording (Selfie's ▶ or Studio's), then pause: it moves, then stops.
    mutating func playAndPause(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        // Two ▶ in the tree at the largest text (the reading row's and the recording row's): the one a finger can reach.
        let plays = app.buttons.matching(identifier: "prompter.playButton")
        func reachable() -> XCUIElement? { plays.allElementsBoundByIndex.first { $0.isHittable } }
        if reachable() == nil { bringReadingControlsOut() }
        let deadline = Date().addingTimeInterval(10)
        while reachable() == nil, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        guard let play = reachable() else {
            let probe = app.element("prompter.probe")
            let frames = plays.allElementsBoundByIndex.map { "\($0.frame) \($0.isHittable)" }.joined(separator: ", ")
            XCTFail("\(step): no ▶ (\(frames); \(probe.exists ? probe.label : "no probe"))", file: file, line: line)
            return
        }
        // By its point: an element tap first scrolls the controls to "show" it, and at the largest text that slid Voice under the finger.
        play.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        var reading = read("\(step) · play", file: file, line: line)
        // Studio from the top may count in first.
        let countIn = Date().addingTimeInterval(15)
        while !reading.isPlaying, reading.countdown != nil, Date() < countIn {
            Thread.sleep(forTimeInterval: 0.5)
            reading = read("\(step) · counting in", file: file, line: line)
        }
        expectMoving(step, file: file, line: line)
        if reachable() == nil { bringReadingControlsOut() }
        (reachable() ?? play).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        expectStill("\(step) · paused", file: file, line: line)
    }

    /// The chevron brings the reading controls out of the sheet.
    func bringReadingControlsOut() {
        let handle = app.element("prompter.sheetHandle")
        // Only when they are folded: a tap on the chevron of a sheet that is out folds it.
        guard handle.exists, (handle.value as? String) != "Shown" else { return }
        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if !handle.matches(NSPredicate(format: "value == 'Shown'"), within: 2) { handle.swipeUp() }
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// Selfie | Studio.
    mutating func switchMode(to name: String, _ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let control = app.segmentedControls["prompter.mode"].buttons[name]
        XCTAssertTrue(control.waitForHittable(timeout: 10), "\(step): no \(name)", file: file, line: line)
        control.tap()
        expectStill("\(step) · \(name)", file: file, line: line)
    }

    /// ⤒ › Back to the top (or the plain ⤒ before the video has a take).
    mutating func backToTheTop(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        bringReadingControlsOut()
        // By its label: the plain ⤒ has no identifier, the menu is `prompter.topMenu`, and a folded row keeps one in the tree.
        let tops = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Back to the top'"))
        _ = tops.firstMatch.exists(within: 5)
        guard let top = tops.allElementsBoundByIndex.first(where: \.isHittable) else {
            XCTFail("\(step): no ⤒ to touch", file: file, line: line)
            return
        }
        top.tap()
        if top.identifier == "prompter.topMenu" {
            let item = app.buttons.matching(
                NSPredicate(format: "identifier != 'prompter.topMenu' AND (label BEGINSWITH 'Back to the top' OR label CONTAINS 'Redo the start')")
            ).firstMatch
            XCTAssertTrue(item.exists(within: 5), "\(step): no Back to the top in ⤒", file: file, line: line)
            item.tap()
        }
        let reading = read("\(step) · top", file: file, line: line)
        XCTAssertEqual(reading.offset, 0, accuracy: 0.6, "\(step): not at the top", file: file, line: line)
        expectStill(step, file: file, line: line)
    }

    /// ⤒ › New video.
    mutating func newVideo(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        bringReadingControlsOut()
        // The menu reads as a pop-up button, and a folded row keeps another in the tree: the one a finger can reach.
        let menus = app.descendants(matching: .any).matching(identifier: "prompter.topMenu")
        let deadline = Date().addingTimeInterval(10)
        while !menus.allElementsBoundByIndex.contains(where: \.isHittable), Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        guard let menu = menus.allElementsBoundByIndex.first(where: \.isHittable) else {
            XCTFail("\(step): no ⤒ menu", file: file, line: line)
            return
        }
        menu.tap()
        let newVideo = app.buttons["prompter.newVideo"].firstMatch
        XCTAssertTrue(newVideo.exists(within: 5), "\(step): no New video", file: file, line: line)
        newVideo.tap()
        expectStill(step, file: file, line: line)
    }

    /// Leaves Cue for the Home Screen and comes back.
    mutating func throughTheHomeScreen(_ step: String, seconds: UInt32 = 2, file: StaticString = #filePath, line: UInt = #line) {
        XCUIDevice.shared.press(.home)
        sleep(seconds)
        app.activate()
        XCTAssertTrue(probe.exists(within: 15) || app.buttons["review.backButton"].exists(within: 5), "\(step): Cue didn't come back", file: file, line: line)
    }

    /// Every step's answer time, slowest first, for the test's log.
    func report() -> String {
        String(format: "longest main-thread stall: %.2f s\n", worstStall)
            + timings.sorted { $0.seconds > $1.seconds }.prefix(8).map { String(format: "%.2f s  %@", $0.seconds, $0.step) }.joined(separator: "\n")
    }
}
