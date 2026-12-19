//
//  EditorApp.swift
//  Cue StudioUITests
//

import XCTest

/// Opens the editor on the "3 morning habits" take (a small real video), from its review.
@MainActor
enum EditorApp {
    /// How the toolbar is dragged to bring a tool into reach. At 300 pt a second the bar stops where the drag ends (30/10/2026: 320 of
    /// 330 pt, the rest is the touch's slop); at 600 it glides on past the tool. The hold after the drag lets the bar settle before
    /// the tool's frame is read again.
    static let toolbarDragVelocity: XCUIGestureVelocity = 300
    static let toolbarDragHold: TimeInterval = 0.1
    /// `CreatorWorkflow` holds longer after each drag, the way a thumb rests before it taps.
    static let creatorDragHold: TimeInterval = 0.3

    /// `demo`: Take 3 is the v10 design's 21.6 s edit (`SampleEdit.demo`): two clips (cut at 12.4 s), eight caption lines, a title
    /// and a subtitle, four pauses already found, music with a beat under the whole video, a B-roll window (4.2–8 s) and a
    /// voice-over (0.5–4.5 s).
    static func open(
        sampleVideo: Bool = true, demo: Bool = false, animations: Bool = false, appLanguage: String? = nil, arguments: [String] = []
    ) -> XCUIApplication {
        let app = CueApp.launch(
            seeded: true, sampleVideo: sampleVideo, appLanguage: appLanguage, animations: animations,
            extraArguments: (demo ? ["-uiTestDemoEdit"] : []) + arguments
        )
        // Takes is the second tab; its label is "Takes" only in some languages (`-uiTestAppLanguage`).
        XCTAssertTrue(app.cueTabBar.exists(within: 15))
        let named = app.cueTabs["Takes"]
        let tab = named.exists ? named : app.cueTabs.element(boundBy: 1)
        XCTAssertTrue(tab.exists(within: 5))
        tab.tap()
        let row = app.takeRow()
        XCTAssertTrue(row.exists(within: 5))
        // On its title: the card's stage tag ("Post ›") is a button that goes straight to sharing, and in some languages (Spanish's
        // two-line title) the card's middle is on it.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.2)).tap()
        let edit = app.buttons["review.editButton"]
        // At the accessibility text sizes the review's controls grow and scroll (`review.controls`, DESIGN_PROJECT §53): at the largest
        // one Edit, in their lazy 2 × 2 grid, starts below the fold and is only drawn once they scroll to it.
        let controls = app.element("review.controls")
        XCTAssertTrue(waitUntil(5) { edit.exists || controls.exists }, "No review")
        if controls.exists { app.scroll(to: edit, in: controls) }
        XCTAssertTrue(edit.exists(within: 5))
        edit.tap()
        waitUntilReady(app)
        return app
    }

    /// The tools stay off until the video is ready (`isReady`), and the timeline then takes its place: a tap before that is lost,
    /// and so is one while "Opening your edit" fades away over the editor.
    static func waitUntilReady(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let tools = app.buttons["edit.toolbar.edit"]
        XCTAssertTrue(tools.exists(within: 10), "No editor", file: file, line: line)
        let deadline = Date().addingTimeInterval(10)
        while !tools.isEnabled, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        XCTAssertTrue(tools.isEnabled, "The editor's tools never turned on", file: file, line: line)
        XCTAssertTrue(app.descendants(matching: .any)["edit.opening"].isGone(within: 5), "Opening your edit stayed", file: file, line: line)
    }

    /// Shows a tab of Text style (`styles`, `font`, `color`, `motion`), or `animated`: Styles filtered to the six that play their
    /// way in (a filter of Styles since canvas 2 R3).
    static func showTextTab(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.buttons["edit.panel.tab.\(id == "animated" ? "styles" : id)"]
        XCTAssertTrue(tab.exists(within: 5), id, file: file, line: line)
        tab.tap()
        guard id == "animated" else { return }
        let filter = app.buttons["edit.textFilter.animated"]
        XCTAssertTrue(filter.exists(within: 5), "The Animated filter", file: file, line: line)
        filter.tap()
    }

    /// Taps a toolbar tool, scrolling the toolbar to it first when it's off screen.
    static func tapTool(_ app: XCUIApplication, _ id: String) {
        // Adjust, Skin and Background at a clip's reach are Edit's clip tools: the main bar has the whole video's (`adjustVideo`,
        // `skinVideo`, `backgroundVideo`) and the clip actions that work on the clip under the playhead (Reorder, Freeze frame…).
        if ["adjust", "skin", "background"].contains(id), !app.buttons["edit.toolbar.\(id)"].exists,
           app.buttons["edit.toolbar.edit"].exists {
            app.buttons["edit.toolbar.edit"].tap()
        }
        let button = app.buttons["edit.toolbar.\(id)"]
        XCTAssertTrue(button.exists(within: 5), id)
        bringIntoReach(app, button, id, hold: toolbarDragHold)
        button.tap()
    }

    /// Drags the toolbar until the `id` tool is inside `toolReach`, at most `maxDrags` times; says how many drags that took. The
    /// tools run on past the screen's trailing edge (the right, and the left in Arabic): the tool is brought to the middle of the
    /// reach, at most the reach's width at a time.
    @discardableResult
    static func bringIntoReach(_ app: XCUIApplication, _ button: XCUIElement, _ id: String, hold: TimeInterval, maxDrags: Int = 8) -> Int {
        let bar = app.descendants(matching: .any)["edit.toolbar"].frame
        let reach = toolReach(app, for: id, in: bar)
        var frame = button.frame
        var drags = 0
        while frame.minX < reach.minX || frame.maxX > reach.maxX, drags < maxDrags {
            let distance = max(-reach.width + 40, min(reach.width - 40, reach.midX - frame.midX))
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: reach.midX - distance / 2, dy: bar.midY))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)), withVelocity: toolbarDragVelocity,
                thenHoldForDuration: hold
            )
            drags += 1
            frame = button.frame
        }
        return drags
    }

    /// The part of the toolbar a tool can be touched in: inside the screen, after the ‹ back and before the pinned Delete (a tool
    /// scrolled under Delete is on the screen but covered: a tap there would hit Delete).
    static func toolReach(_ app: XCUIApplication, for id: String, in bar: CGRect) -> CGRect {
        var reach = bar.intersection(app.windows.firstMatch.frame)
        let back = app.buttons["edit.toolbar.back"]
        if back.exists, id != "back" { reach = reach.divided(atDistance: max(0, back.frame.maxX - reach.minX), from: .minXEdge).remainder }
        let delete = app.buttons["edit.toolbar.delete"]
        if delete.exists, id != "delete" { reach.size.width = max(0, delete.frame.minX - reach.minX) }
        return reach
    }

    /// Moves the playhead forward by dragging the timeline's content to the left, about
    /// `points` (44 points per second at the starting zoom), slowly and held at the end so it
    /// doesn't glide on. A loaded Simulator can still lose the hold and glide on from `velocity`
    /// (points a second): a step that needs the playhead near where it stopped drags slower.
    static func scrub(_ app: XCUIApplication, points: CGFloat = 300, velocity: XCUIGestureVelocity = 400) {
        let timeline = app.descendants(matching: .any)["edit.timeline"]
        XCTAssertTrue(timeline.exists(within: 5))
        let width = timeline.frame.width
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).withOffset(CGVector(dx: points / 2, dy: 0))
        let end = start.withOffset(CGVector(dx: -min(points, width - 20), dy: 0))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0.4)
    }

    /// Where the playhead is once the timeline has stopped, from the time under the video ("00:06.7 / 00:21.6"): read until it's the
    /// same twice, 0.3 s apart, since a loaded Simulator glides on after the finger let go.
    static func playhead(_ app: XCUIApplication) -> TimeInterval {
        func shown() -> String { app.staticTexts["edit.timeLabel"].value as? String ?? "" }
        var label = shown()
        for _ in 0..<20 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            let now = shown()
            if now == label { break }
            label = now
        }
        guard let match = label.firstMatch(of: /(\d+):(\d+(?:\.\d+)?)/), let minutes = Double(match.1), let rest = Double(match.2) else { return 0 }
        return minutes * 60 + rest
    }

    /// Drags the timeline until the playhead stops within a few tenths of `second` (44 points a second at the starting zoom), reading
    /// where it stopped and correcting it, and checks that it got there.
    static func scrub(_ app: XCUIApplication, to second: TimeInterval, file: StaticString = #filePath, line: UInt = #line) {
        let timeline = app.descendants(matching: .any)["edit.timeline"]
        XCTAssertTrue(timeline.exists(within: 5), file: file, line: line)
        var now = playhead(app)
        for _ in 0..<6 where abs(now - second) > 0.4 {
            let room = timeline.frame.width * 0.45
            let distance = max(-room, min(room, CGFloat(second - now) * 44))
            let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).withOffset(CGVector(dx: distance / 2, dy: 0))
            start.press(
                forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -distance, dy: 0)), withVelocity: 200, thenHoldForDuration: 0.5
            )
            now = playhead(app)
        }
        XCTAssertEqual(now, second, accuracy: 0.4, "The playhead didn't stop near \(second) s", file: file, line: line)
    }

    /// ▾ beside the current track's icon brings every track out (`TimelineTrackChoice`), so each is in its place under the
    /// video track (`trackMiddle`): media, texts, captions, then the audio ones. Nothing when they're out.
    static func showEveryTrack(_ app: XCUIApplication) {
        let timeline = app.descendants(matching: .any)["edit.timeline"]
        XCTAssertTrue(timeline.exists(within: 5))
        // Collapsed, the timeline holds the ruler, the video track and one 44 pt track (144 pt); out, every track shows.
        let collapsed = { timeline.frame.height < 144 + 20 }
        guard collapsed() else { return }
        timeline.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 20, dy: 92 + 22)).tap()
        let end = Date().addingTimeInterval(3)
        while collapsed(), Date() < end {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertFalse(collapsed(), "▾ didn't bring the tracks out")
        // The tracks settle (a spring, about 0.5 s) before one is tapped by its place.
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
    }

    /// How far from the timeline's top the middle of track `index` is (0 is the first under the video), every track out and
    /// `count` of them (the demo has 5): under the ruler (28 pt) and the video track (56), 6 pt apart, sharing the timeline's
    /// height (each 28–44 pt, every one showing). `largeText` (xxLarge and up, `EditorHeightClass` compact): a 24 pt ruler, a 48 pt video
    /// track, tracks of 24–40 pt (about 27 at the largest size on a Pro Max).
    static func trackMiddle(_ index: Int, of count: Int, in timeline: XCUIElement, largeText: Bool = false) -> CGFloat {
        let (ruler, video, shortest, tallest): (CGFloat, CGFloat, CGFloat, CGFloat) = largeText ? (24, 48, 24, 40) : (28, 56, 28, 44)
        let top = ruler + video + 6
        let fitted = ((timeline.frame.height - top) / CGFloat(count) - 6).rounded(.down)
        let height = min(tallest, max(shortest, fitted))
        return top + CGFloat(index) * (height + 6) + height / 2
    }

    /// A point on the video track, `x` of the way across the timeline (the playhead is at 0.5).
    static func mainTrack(_ app: XCUIApplication, at x: CGFloat) -> XCUICoordinate {
        let timeline = app.descendants(matching: .any)["edit.timeline"]
        XCTAssertTrue(timeline.exists(within: 5))
        // The video track starts under the ruler (24–28 pt) and is 44–56 pt tall.
        return timeline.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0)).withOffset(CGVector(dx: 0, dy: 50))
    }

    /// The player bar's "00:01.2 / 00:21.6": the edit's length (the part after the slash).
    static func length(_ app: XCUIApplication) -> String {
        let time = app.staticTexts["edit.timeLabel"].value as? String ?? ""
        return String((time.components(separatedBy: " / ").last ?? "").prefix(7))
    }

    /// Done always asks "Is it ready to post?": answers it (`ready` by default) and leaves the editor.
    static func done(_ app: XCUIApplication, answer: String = "ready") {
        app.buttons["edit.doneButton"].tap()
        let option = app.buttons["edit.done.\(answer)"]
        XCTAssertTrue(option.exists(within: 5), "No \(answer) answer")
        option.tap()
    }

    /// Clean up (the fifth tool): opens the speech clean-up the way a creator reaches it now.
    static func openPauses(_ app: XCUIApplication) {
        tapTool(app, "pauses")
    }

    /// Captions › ••• › the tool `id` (Find and replace, Select lines, Edit by text, Add a line, Delete all).
    @discardableResult
    static func captionsMenu(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let more = app.buttons["edit.captionsMore"]
        XCTAssertTrue(more.exists(within: 5), "No ••• in Captions")
        more.tap()
        let button = app.buttons[id].firstMatch
        XCTAssertTrue(button.exists(within: 5), "No \(id) in Captions ›  •••")
        return button
    }

    /// Captions › the line at `index`: the playhead goes to its start. Closes the panel after.
    static func goToCaption(_ app: XCUIApplication, _ index: Int) {
        tapTool(app, "captions")
        let line = app.descendants(matching: .any)["edit.captionLine.\(index)"]
        XCTAssertTrue(line.exists(within: 5))
        line.tap()
        app.buttons["edit.panel.apply"].tap()
        // The line stays picked: back to the main tools.
        let back = app.buttons["edit.toolbar.back"]
        if back.exists(within: 2) { back.tap() }
        XCTAssertTrue(app.buttons["edit.toolbar.edit"].exists(within: 5))
    }

    /// The editor's toast, once it says something containing `text`.
    /// A toast saying `text` shows. Matched by its words, not by the first toast found: the screen
    /// under the editor has a toast host of its own, and a toast with a button reads as a group there.
    static func toastSays(_ app: XCUIApplication, _ text: String, timeout: TimeInterval = 3) -> Bool {
        app.descendants(matching: .any).matching(identifier: "toast")
            .matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            .exists(within: timeout)
    }

    /// A picture of the editor and its hierarchy, for `tools/contrast/audit.py`, when `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`
    /// asks for them.
    static func capture(_ app: XCUIApplication, _ name: String) {
        #if !targetEnvironment(simulator)
        // On an iPhone (device-ui) the folder is out of reach: the picture goes into the result bundle.
        XCTContext.runActivity(named: name) { activity in
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        #endif
        guard let path = ProcessInfo.processInfo.environment["CUE_FIDELITY_DIR"] else { return }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
        try? app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
    }
}
