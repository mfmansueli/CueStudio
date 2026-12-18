//
//  TrackBarsUITests.swift
//  Cue StudioUITests
//

import XCTest

/// Every track has its own bar (`EditorToolMenu`, owner 28/10/2026), opened by tapping the track: Captions' Show hides and shows
/// every line, a switch lit while on; Audio's Sound effects opens Cue's effects alone.
@MainActor
final class TrackBarsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The captions track opens the Captions panel, the one the main bar's Captions opens (owner, 07/11/2026): its switch hides
    /// every line and shows them again.
    func testTheCaptionsTrackOpensThePanelWhoseSwitchHidesEveryLine() {
        let app = EditorApp.open(demo: true)
        EditorApp.goToCaption(app, 2)
        // Captions is the current track now, and the current track's icon is ▴: Texts is chosen first, then Captions by its icon.
        openTrack(1, in: app)
        XCTAssertTrue(app.buttons["edit.toolbar.title"].exists(within: 5), "Texts didn't open its bar")
        openTrack(2, in: app)
        // A switch, as VoiceOver hears it: not a button.
        let show = app.switches["edit.captionsToggle"]
        XCTAssertTrue(show.exists(within: 5), "The captions track didn't open the Captions panel")
        XCTAssertTrue(isOn(show))
        let caption = app.descendants(matching: .any)["edit.captionHandle"].firstMatch
        XCTAssertTrue(caption.exists(within: 5), "No caption on the preview")
        show.tap()
        XCTAssertFalse(isOn(show), "Show didn't turn off")
        XCTAssertTrue(caption.isGone(within: 5), "Show off didn't hide the lines")
        show.tap()
        XCTAssertTrue(isOn(show), "Show didn't turn on")
        XCTAssertTrue(caption.exists(within: 5), "Show on didn't bring the lines back")
        XCTAssertTrue(app.buttons["edit.captionsTranslateButton"].exists)
    }

    func testTheAudioBarsSoundEffectsOpensTheEffectsAlone() {
        let app = EditorApp.open(demo: true)
        openTrack(3, in: app)
        EditorApp.tapTool(app, "soundEffects")
        let effect = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'edit.effect.add.'")).firstMatch
        XCTAssertTrue(effect.exists(within: 5), "Sound effects didn't open the effects")
        XCTAssertFalse(app.buttons["edit.addMusicButton"].exists, "Sound effects shows the music from Files too")
        effect.tap()
        XCTAssertTrue(effect.isGone(within: 5), "Adding an effect didn't close the sheet")
    }

    /// At the largest text size the tracks are about 27 pt tall: each bar's reach stays on its own track (the music's 44 pt covered the
    /// voice-over's top), and a tap in the middle of each track picks that track's bar.
    func testAtTheLargestTextEachTrackIsTappedOnItsOwn() {
        let app = EditorApp.open(demo: true, arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let timeline = app.descendants(matching: .any)["edit.timeline"]
        XCTAssertTrue(timeline.exists(within: 10))
        EditorApp.showEveryTrack(app)
        let music = app.buttons["edit.timeline.bar.music"].firstMatch, voice = app.buttons["edit.timeline.bar.voiceOver"].firstMatch
        XCTAssertTrue(music.exists(within: 5) && voice.exists, "The demo's music and voice-over aren't on the timeline")
        // Only the heights: the two bars needn't share a moment for one track's reach to cover the other's.
        let (upper, lower) = music.frame.minY < voice.frame.minY ? (music.frame, voice.frame) : (voice.frame, music.frame)
        XCTAssertLessThanOrEqual(upper.maxY, lower.minY + 1, "The music's reach covers the voice-over (\(music.frame) over \(voice.frame))")
        for (index, tool) in [(3, "edit.toolbar.beats"), (4, "edit.toolbar.reRecord")] {
            // Picking a bar puts the other tracks away: out again before each.
            EditorApp.showEveryTrack(app)
            let y = EditorApp.trackMiddle(index, of: 5, in: timeline, largeText: true)
            timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 110, dy: y)).tap()
            XCTAssertTrue(app.descendants(matching: .any)[tool].firstMatch.exists(within: 5), "A tap in the middle of track \(index) didn't pick its bar (\(tool))")
        }
    }

    // MARK: - Helpers

    /// The demo's five tracks out (Photos and videos, Texts, Captions, Music, Voice-over) and the one at `index` tapped by its icon.
    private func openTrack(_ index: Int, in app: XCUIApplication) {
        let timeline = app.descendants(matching: .any)["edit.timeline"]
        EditorApp.showEveryTrack(app)
        timeline.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 20, dy: EditorApp.trackMiddle(index, of: 5, in: timeline))).tap()
    }

    /// A switch's value as XCUITest reads it: "On" (its VoiceOver value) or "1".
    private func isOn(_ element: XCUIElement) -> Bool {
        ["On", "1"].contains(element.value as? String)
    }
}
