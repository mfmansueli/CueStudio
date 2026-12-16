//
//  FirstVideoCaptionsDeviceUITests.swift
//  Cue StudioUITests
//

import XCTest

/// A new creator's first video on a real iPhone, as one of them reported it without captions (16/12/2026): the iPhone in English in
/// Turkey ("en-TR"), the practice of the first flight, "Record my first video" reading its script with Voice Following on, then
/// Quick edit › Captions on Automatic and again in English picked by hand. The voice comes from outside: whoever runs it (or the Mac
/// beside the iPhone) reads the script out loud each time the log says `CUE SPEAK`, for 25 seconds. In memory: nothing stays on the
/// iPhone. Opt-in: `CUE_DEVICE=… TEST_RUNNER_CUE_FIRST_VIDEO=1 scripts/test.sh device-ui FirstVideoCaptionsDeviceUITests`.
@MainActor
final class FirstVideoCaptionsDeviceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheFirstVideoReadFromThePracticeScriptIsCaptioned() throws {
        guard ProcessInfo.processInfo.environment["CUE_FIRST_VIDEO"] != nil else {
            throw XCTSkip("On an iPhone, with someone to read the script: TEST_RUNNER_CUE_FIRST_VIDEO=1")
        }
        let languages = ProcessInfo.processInfo.environment["CUE_FIRST_VIDEO_LANGUAGES"] ?? "en-TR, tr-TR"
        let app = CueApp.launch(
            seeded: false, systemLanguage: languages, animations: true,
            extraArguments: ["-uiTestOnboarding", "-uiTestOnboardingStep", "voice", "-uiTestPermissions", "granted"]
        )
        let next = app.buttons["onboarding.continue"]
        XCTAssertTrue(next.exists(within: 15))
        next.tap()
        allowSystemAlerts()
        XCTAssertTrue(app.element("practice.chip").exists(within: 15), "No practice")
        sleep(3)
        print("FIRST VIDEO practice voice: \(app.element("practice.voiceStatus").value as? String ?? "?")")
        app.buttons["practice.play"].tap()
        let forReal = app.buttons["practice.recordForReal"]
        XCTAssertTrue(forReal.exists(within: 10))
        // The count-in, then a first reading for practice.
        sleep(3)
        speak()
        capture(app, "first-video-practice")
        forReal.tap()
        let record = app.buttons["prompter.recordButton"]
        XCTAssertTrue(record.exists(within: 15), "No recorder")
        sleep(3)
        record.tap()
        XCTAssertTrue(app.element("prompter.recordingBadge").exists(within: 15), "The take didn't start")
        speak()
        capture(app, "first-video-recorded")
        if record.exists { record.tap() }
        let edit = app.buttons["review.editButton"]
        XCTAssertTrue(edit.exists(within: 30), "No review after the take")
        edit.tap()
        EditorApp.waitUntilReady(app)
        let flow = CreatorWorkflow("first-video", app: app)
        flow.tool("captions")
        for language in ["automatic", "english"] {
            let make = app.buttons["edit.captionsMakeButton"]
            if make.exists(within: 5) { make.tap() }
            let line = app.element("edit.captionLine.0")
            let found = line.exists(within: 90)
            let status = app.element("edit.captionsStatus")
            print("FIRST VIDEO \(language): first line “\(found ? line.label : "none")” · status “\(status.exists ? status.label : "")”")
            capture(app, "first-video-captions-\(language)")
            XCTAssertTrue(found, "No captions in \(language): \(status.exists ? status.label : "no reason given")")
            guard language == "automatic" else { break }
            app.buttons["edit.captionsLanguage"].tap()
            let english = app.buttons["edit.captionsLanguage.en-US"]
            app.scroll(to: english)
            english.tap()
            sleep(2)
        }
    }

    private func speak() {
        print("CUE SPEAK")
        fflush(stdout)
        sleep(26)
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
