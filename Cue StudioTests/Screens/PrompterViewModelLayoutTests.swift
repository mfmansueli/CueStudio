//
//  PrompterViewModelLayoutTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

/// The Selfie layout in `PrompterViewModel+Layout`: safe zone, the compact recording bar, reading
/// line, text window and "Reset to Recommended".
@MainActor
@Suite("PrompterViewModel layout")
struct PrompterViewModelLayoutTests {
    private struct Scenario {
        let viewModel: PrompterViewModel
        let preferences: PreferencesService
        let toast: ToastService
        let defaults: TestDefaults
    }

    private func makeScenario(script: Script? = TestData.script(platform: .tiktok), defaults: TestDefaults = TestDefaults(),
                              prompter: PrompterSettings = PrompterSettings(), showsSafeZones: Bool = true) -> Scenario {
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: script.map { [$0] } ?? []))
        library.load()
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.camera.countdown = .off
        preferences.camera.showsSafeZones = showsSafeZones
        preferences.prompter = prompter
        let toast = ToastService()
        let viewModel = PrompterViewModel(
            launch: PrompterLaunch(scriptID: script?.id, mode: .selfie),
            library: library, takes: TakeLibraryService(repository: FakeTakeRepository()), preferences: preferences,
            profile: CreatorProfileService(defaults: defaults.defaults), rules: TestData.rulesService(),
            camera: FakeCamera(), audio: FakeAudioMeter(), microphones: FakeMicrophones(), speech: FakeSpeechTranscriber(),
            languages: TestData.languages(defaults: defaults.defaults),
            remote: RemoteControlService(transport: FakeRemoteTransport()), toast: toast
        )
        return Scenario(viewModel: viewModel, preferences: preferences, toast: toast, defaults: defaults)
    }

    // MARK: - Measuring

    @Test func aScreenWithNoSizeYetNeverShrinksTheTextWindow() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        viewModel.screenMeasured(CGSize(width: 402, height: 874))
        viewModel.measured { $0.toolbarTop = 600 }
        let window = viewModel.readingLayout.windowRect
        // The first look's window: 68% of the screen's width.
        #expect(abs(window.width - 402 * PrompterSettings.defaultReadingWidth) < 1)

        viewModel.screenMeasured(.zero)
        viewModel.screenMeasured(CGSize(width: 402, height: 0))
        #expect(viewModel.readingLayout.windowRect == window)

        // A real change of size (an iPad's window) still counts.
        viewModel.screenMeasured(CGSize(width: 744, height: 1133))
        #expect(viewModel.screenMetrics.screen == CGSize(width: 744, height: 1133))
    }

    // MARK: - Recording

    @Test func theSafeZoneStaysOnWhileRecordingAndAfterTheTakeStops() async {
        // Reels has no monetization minimum, so the second tap stops without a warning.
        let scenario = makeScenario(script: TestData.script(text: TestData.words(2000), platform: .reels))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(viewModel.showsSafeZone)

        await viewModel.recordButtonTapped()
        #expect(viewModel.isRecording)
        #expect(viewModel.showsSafeZone)

        await viewModel.recordButtonTapped()
        #expect(!viewModel.isRecording)
        #expect(viewModel.showsSafeZone)
    }

    @Test func recordingStartsWithTheCompactBarAndATapBringsTheWholeOneBack() async {
        let scenario = makeScenario(script: TestData.script(text: TestData.words(2000), platform: .reels))
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        // Not recording: the whole bar, never the compact one.
        #expect(!viewModel.showsCompactBar)

        await viewModel.recordButtonTapped()
        #expect(viewModel.isRecording)
        #expect(viewModel.showsCompactBar)

        viewModel.bar.expand()
        #expect(!viewModel.showsCompactBar)
        viewModel.bar.collapse()
        #expect(viewModel.showsCompactBar)

        // Stopping closes the bar again, and the next take starts compact.
        viewModel.bar.expand()
        await viewModel.recordButtonTapped()
        #expect(!viewModel.isRecording)
        #expect(!viewModel.bar.isExpanded)
        #expect(!viewModel.showsCompactBar)
    }

    // MARK: - Reading line

    @Test func draggingTheLineStoresItsDistanceFromTheLens() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.moveReadingLine(toY: 200)
        #expect(scenario.viewModel.session.prompter.readingLineOffset == 169)
        // A change for this take; Creator Setup keeps the recommended line.
        #expect(scenario.preferences.prompter.readingLineOffset == nil)
        #expect(scenario.viewModel.readingLayout.lineY == 200)
    }

    @Test func arrowsNudgeTheLineFromWhereItIs() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.nudgeReadingLine(by: ReadingLayout.nudge)
        #expect(scenario.viewModel.session.prompter.readingLineOffset == 126)
        scenario.viewModel.nudgeReadingLine(by: -2 * ReadingLayout.nudge)
        #expect(scenario.viewModel.session.prompter.readingLineOffset == 110)
    }

    @Test func theLineIsMeasuredFromThisDevicesLens() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.measured {
            $0.topInset = 20
            $0.topBarBottom = 64
        }
        #expect(scenario.viewModel.readingLayout.lensY == 10)
        #expect(scenario.viewModel.readingLayout.lineOffset == ReadingLayout.recommendedFrontOffset)
    }

    // MARK: - Safe zone

    /// The zone follows the recording's network: the script's, then the one the recorder's chip picks (never a network saved in Settings).
    @Test func theSafeZoneFollowsTheRecordingsNetwork() throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        #expect(viewModel.safeZone == .platform(.tiktok))
        // A network an older build saved as the pick is ignored.
        viewModel.session.prompter.safeZoneKey = SafeZoneChoice.platform(.reels).key
        #expect(viewModel.safeZone == .platform(.tiktok))
        viewModel.setPlatform(.shorts)
        #expect(viewModel.safeZone == .platform(.shorts))

        let shorts = try #require(TestData.rules.safeZone(for: .shorts))
        let expected = viewModel.frameGeometry.toScreen(shorts.recommendedContentRect, in: shorts.videoSize)
        #expect(viewModel.safeZoneContentRect == expected)
    }

    /// Freestyle records for the creator's usual network (TikTok by default), so its zone shows.
    @Test func freestyleShowsTheUsualNetworksSafeZone() {
        let scenario = makeScenario(script: nil)
        defer { scenario.defaults.tearDown() }
        #expect(scenario.viewModel.safeZone == .platform(CreatorProfile().defaultPlatform))
        #expect(scenario.viewModel.showsSafeZone)
    }

    @Test func horizontalVideoHasNoSafeZone() async {
        let scenario = makeScenario(script: TestData.script(platform: .youtube))
        defer { scenario.defaults.tearDown() }
        await scenario.viewModel.appear()
        // YouTube's 16:9 is recommended, not applied, until the creator accepts it.
        #expect(scenario.viewModel.safeZone != nil)
        scenario.viewModel.useRecommendedSetup()
        #expect(scenario.viewModel.safeZone == nil)
        #expect(!scenario.viewModel.showsSafeZone)
        await scenario.viewModel.disappear()
    }

    @Test func customSafeZoneUsesTheCreatorsMargins() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.session.prompter.safeZoneKey = SafeZoneChoice.custom.key
        scenario.viewModel.session.prompter.customSafeZone = SafeZoneMargins(top: 10, bottom: 20, left: 5, right: 5)
        let frame = scenario.viewModel.frameGeometry.frameRect
        let content = scenario.viewModel.safeZoneContentRect
        #expect(content.map { abs($0.minY - (frame.minY + frame.height * 0.1)) < 0.01 } == true)
        #expect(content.map { abs(frame.maxY - $0.maxY - frame.height * 0.2) < 0.01 } == true)
    }

    // MARK: - Geometry

    @Test func overlaysFollowWhereThePreviewDrewTheImage() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let drawn = CGRect(x: 0, y: 50, width: 402, height: 402 * 16 / 9)
        scenario.viewModel.cameraImageMoved(to: drawn)
        #expect(scenario.viewModel.frameGeometry.sensorRect == drawn)
    }

    @Test func sheetsStopUnderTheTextWindowAsItWasWhenTheyOpened() {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let viewModel = scenario.viewModel
        let bottom = viewModel.readingLayout.windowRect.maxY
        viewModel.sheet = .display
        #expect(viewModel.sheetCeiling == bottom)
        scenario.viewModel.session.prompter.textWindowHeight = 200
        #expect(viewModel.sheetCeiling == bottom)
        viewModel.sheet = nil
        viewModel.sheet = .display
        #expect(viewModel.sheetCeiling == viewModel.readingLayout.windowRect.maxY)
        #expect(viewModel.sheetCeiling != bottom)
    }

    @Test func freestyleSheetsHaveNoCeiling() {
        let scenario = makeScenario(script: nil)
        defer { scenario.defaults.tearDown() }
        scenario.viewModel.sheet = .camera
        #expect(scenario.viewModel.sheetCeiling == nil)
    }
}
