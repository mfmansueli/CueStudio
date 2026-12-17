//
//  PreferencesServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("PreferencesService")
struct PreferencesServiceTests {
    @Test func settingsPersist() {
        let store = TestDefaults()
        defer { store.tearDown() }
        let service = PreferencesService(defaults: store.defaults)
        service.prompter.size = 40
        service.camera.codec = .h264
        let reloaded = PreferencesService(defaults: store.defaults)
        #expect(reloaded.prompter.size == 40)
        #expect(reloaded.camera.codec == .h264)
    }

    /// A new install opens with the first look of its screen, and Reset my setup brings it back; what a creator saved stays as it was.
    @Test func aNewInstallOpensWithTheFirstLookOfItsScreen() throws {
        let store = TestDefaults()
        defer { store.tearDown() }
        let phone = PreferencesService(defaults: store.defaults, regularWidth: false)
        #expect(phone.prompter == PrompterSettings.firstUse(regularWidth: false))
        #expect(phone.prompter.readingLineOffset == PrompterSettings.firstUseReadingLineOffset)
        phone.prompter.size = 36
        phone.resetPrompter()
        #expect(phone.prompter == PrompterSettings.firstUse(regularWidth: false))

        let padStore = TestDefaults()
        defer { padStore.tearDown() }
        #expect(PreferencesService(defaults: padStore.defaults, regularWidth: true).prompter == PrompterSettings.firstUse(regularWidth: true))

        var saved = PrompterSettings()
        saved.size = 36
        saved.textWindowHeight = 380
        store.defaults.set(try JSONEncoder().encode(saved), forKey: DefaultsKey.prompterSettings)
        let reopened = PreferencesService(defaults: store.defaults, regularWidth: false).prompter
        #expect(reopened.size == 36 && reopened.textWindowHeight == 380 && reopened.readingLineOffset == nil)
    }

    @Test func theCreatorsCuesPersist() {
        let store = TestDefaults()
        defer { store.tearDown() }
        #expect(PreferencesService(defaults: store.defaults).customCues.isEmpty)
        PreferencesService(defaults: store.defaults).customCues = ["laugh", "hold the mug"]
        #expect(PreferencesService(defaults: store.defaults).customCues == ["laugh", "hold the mug"])
    }

    /// The old full script editor is gone: the text size it kept goes at launch.
    @Test func theOldEditorsTextSizeIsRemovedAtLaunch() {
        let store = TestDefaults()
        defer { store.tearDown() }
        store.defaults.set(22, forKey: DefaultsKey.legacyScriptEditorTextSize)
        _ = PreferencesService(defaults: store.defaults)
        #expect(store.defaults.object(forKey: DefaultsKey.legacyScriptEditorTextSize) == nil)
    }

    /// Test 1: Front, AirPods, 4K, 9:16, Large, a set speed — still there after relaunching.
    @Test func creatorSetupPersists() {
        let store = TestDefaults()
        defer { store.tearDown() }
        let service = PreferencesService(defaults: store.defaults)
        service.creatorSetup = CreatorSetupTests.usual()
        let reloaded = PreferencesService(defaults: store.defaults)
        #expect(reloaded.creatorSetup == CreatorSetupTests.usual())
        #expect(reloaded.camera.microphoneName == "AirPods Pro")
    }

    /// Test 8: the teleprompter defaults.
    @Test func teleprompterDefaultsPersist() {
        let store = TestDefaults()
        defer { store.tearDown() }
        let service = PreferencesService(defaults: store.defaults)
        // The smallest size of the slider survives a relaunch.
        service.creatorSetup.textSize = PrompterSettings.sizeRange.lowerBound
        service.creatorSetup.speed = 1.1
        service.creatorSetup.readingLine = .offset(150)
        service.creatorSetup.isMirrored = true
        service.creatorSetup.showsSafeZones = false
        let reloaded = PreferencesService(defaults: store.defaults).creatorSetup
        #expect(reloaded.textSize == 12)
        #expect(reloaded.speed == 1.1)
        #expect(reloaded.readingLine == .offset(150))
        #expect(reloaded.isMirrored)
        #expect(!reloaded.showsSafeZones)
    }

    @Test func settingsSavedBeforeTheMicrophoneNameStillLoad() throws {
        let store = TestDefaults()
        defer { store.tearDown() }
        var camera = CameraSettings()
        camera.resolution = .uhd4K
        camera.microphoneID = "usb-mic"
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(camera)) as? [String: Any])
        json.removeValue(forKey: "microphoneName")
        store.defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: DefaultsKey.cameraSettings)
        let service = PreferencesService(defaults: store.defaults)
        #expect(service.camera.resolution == .uhd4K)
        #expect(service.creatorSetup.microphone == .input(id: "usb-mic", name: "Microphone"))
    }

    @Test func resetCreatorSetupRestoresRecordingAndReadingDefaults() {
        let store = TestDefaults()
        defer { store.tearDown() }
        let service = PreferencesService(defaults: store.defaults)
        service.creatorSetup = CreatorSetupTests.usual()
        service.camera.countdown = .ten
        service.prompter.font = .newYork
        service.resetCreatorSetup()
        let firstLook = PrompterSettings.firstUse(regularWidth: PreferencesService.isRegularWidthDevice)
        #expect(service.creatorSetup == CreatorSetup(prompter: firstLook))
        // "Reset my setup" is the whole camera too, the countdown included.
        #expect(service.camera == CameraSettings())
        #expect(service.prompter == firstLook)
    }

    @Test func existingStoredAppearanceBecomesTheCreatorDefaultWithoutRewritingIt() throws {
        let store = TestDefaults()
        defer { store.tearDown() }
        var old = PrompterSettings()
        old.font = .newYork
        old.size = 38
        old.textColor = .cream
        old.readingWidth = 0.63
        old.textWindowHeight = 220
        old.readingLineOffset = 190
        old.cameraBlur = 6
        old.scrollMode = .voice
        let data = try JSONEncoder().encode(old)
        store.defaults.set(data, forKey: DefaultsKey.prompterSettings)
        let preferences = PreferencesService(defaults: store.defaults)
        let session = SessionSetupService(preferences: preferences)
        #expect(session.prompter == old)
        #expect(store.defaults.data(forKey: DefaultsKey.prompterSettings) == data)
        session.prompter.font = .rounded
        #expect(store.defaults.data(forKey: DefaultsKey.prompterSettings) == data)
    }

    @Test func unreadableSettingsFallBackToDefaults() {
        let store = TestDefaults()
        defer { store.tearDown() }
        store.defaults.set(Data("not json".utf8), forKey: DefaultsKey.prompterSettings)
        let service = PreferencesService(defaults: store.defaults)
        // Nothing readable is a first open: the screen's first look.
        #expect(service.prompter == PrompterSettings.firstUse(regularWidth: PreferencesService.isRegularWidthDevice))
    }

    // MARK: - Voice Following for everyone (31/10/2026)

    @Test func aSteadySavedByAnOlderBuildMovesToVoiceFollowingOnceAndAPickedSteadyStays() throws {
        let store = TestDefaults()
        defer { store.tearDown() }
        store.defaults.set(Data(#"{"size":40,"scrollMode":"steady"}"#.utf8), forKey: DefaultsKey.prompterSettings)
        let service = PreferencesService(defaults: store.defaults)
        #expect(service.prompter.scrollMode == .voice)
        #expect(service.prompter.size == 40)
        // The creator picks Steady again: it is theirs now, and the next launch keeps it.
        service.prompter.scrollMode = .steady
        #expect(PreferencesService(defaults: store.defaults).prompter.scrollMode == .steady)
    }

    // MARK: - The reading line saved before v30

    @Test func aLowReadingLineSavedBeforeV30IsClearedOnce() throws {
        let store = TestDefaults()
        defer { store.tearDown() }
        var old = PrompterSettings()
        old.readingLineOffset = 300
        store.defaults.set(try JSONEncoder().encode(old), forKey: DefaultsKey.prompterSettings)
        let service = PreferencesService(defaults: store.defaults)
        #expect(service.prompter.readingLineOffset == nil, "the box opens near the top again")
        // From then on whatever the creator sets stays.
        service.prompter.readingLineOffset = 300
        #expect(PreferencesService(defaults: store.defaults).prompter.readingLineOffset == 300)
    }

    @Test func aReadingLineNearTheCameraIsKept() throws {
        let store = TestDefaults()
        defer { store.tearDown() }
        var saved = PrompterSettings()
        saved.readingLineOffset = 120
        store.defaults.set(try JSONEncoder().encode(saved), forKey: DefaultsKey.prompterSettings)
        #expect(PreferencesService(defaults: store.defaults).prompter.readingLineOffset == 120)
    }
}
