//
//  OnboardingViewModelTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The first flight's work between the chapters: the first script, the permissions and the end.
@MainActor
@Suite("OnboardingViewModel")
struct OnboardingViewModelTests {
    private struct Scenario {
        let model: OnboardingViewModel
        let onboarding: OnboardingService
        let permissions: StubPermissions
        let library: ScriptLibraryService
        let profile: CreatorProfileService
        let ideaDraft: IdeaDraftService
        let presentation: PresentationService
        let defaults: TestDefaults
    }

    private func make(grants: Bool = true) -> Scenario {
        let defaults = TestDefaults()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []), now: { TestData.now })
        library.load()
        let profile = CreatorProfileService(defaults: defaults.defaults)
        let onboarding = OnboardingService(defaults: defaults.defaults)
        onboarding.resolve(hasExistingContent: false)
        let ideaDraft = IdeaDraftService()
        let presentation = PresentationService()
        let permissions = StubPermissions(grants: grants)
        let model = OnboardingViewModel(
            onboarding: onboarding, permissions: permissions, library: library, profile: profile, ideaDraft: ideaDraft, presentation: presentation
        )
        return Scenario(
            model: model, onboarding: onboarding, permissions: permissions, library: library,
            profile: profile, ideaDraft: ideaDraft, presentation: presentation, defaults: defaults
        )
    }

    // MARK: - The practice script

    /// The same script for any topic, there at once: nothing is written and nothing waits for a model.
    @Test func thePracticeScriptIsThereAtOnceWhateverTheTopic() {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        scenario.onboarding.addCustom("Budget travel")
        scenario.model.prepareScript()
        #expect(scenario.model.script == .practice())
        #expect(scenario.model.readyAt != nil)
        #expect(scenario.model.script?.text.contains("Budget travel") == false)
    }

    // MARK: - Permissions

    @Test func theMicrophoneIsAskedFirstThenSpeechThenTheCamera() async {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        #expect(!scenario.model.hasAnsweredEverything)
        await scenario.model.askPermissions()
        #expect(scenario.model.microphone == .allowed && scenario.model.speech == .allowed && scenario.model.camera == .allowed)
        #expect(scenario.model.hasAnsweredEverything)
    }

    @Test func aRefusalNeverBlocksTheFlightAndSpeechIsNotAskedWithoutTheMicrophone() async {
        let scenario = make(grants: false)
        defer { scenario.defaults.tearDown() }
        await scenario.model.askPermissions()
        #expect(scenario.model.microphone == .denied && scenario.model.camera == .denied)
        #expect(scenario.model.speech == .notAsked)
        #expect(scenario.model.hasAnsweredEverything, "answered, so the flight goes on")
    }

    @Test func eachRowAsksOnlyForItsOwnPermission() async {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        await scenario.model.askCamera()
        #expect(scenario.model.camera == .allowed)
        #expect(scenario.model.microphone == .notAsked && scenario.model.speech == .notAsked)
        await scenario.model.askMicrophone()
        #expect(scenario.model.microphone == .allowed && scenario.model.speech == .allowed)
        #expect(scenario.model.hasAnsweredEverything)
        #expect(!scenario.model.hasDenied)
    }

    @Test func aRefusedPermissionIsReportedSoTheScreenCanPointToSettings() async {
        let scenario = make(grants: false)
        defer { scenario.defaults.tearDown() }
        #expect(!scenario.model.hasDenied)
        await scenario.model.askMicrophone()
        #expect(scenario.model.hasDenied)
        #expect(scenario.model.camera == .notAsked, "the other row is still open")
        await scenario.model.askCamera()
        #expect(scenario.model.hasAnsweredEverything, "a refusal still lets the flight go on")
    }

    // MARK: - The end

    @Test func theChoicesGoWhereTheAppReadsThem() {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        scenario.onboarding.toggle(.niche(.food))
        scenario.onboarding.addCustom("Budget travel")
        scenario.onboarding.platform = .shorts
        scenario.model.applyChoices()
        #expect(scenario.profile.profile.niches == [.food])
        #expect(scenario.profile.profile.customTopics == ["Budget travel"])
        #expect(scenario.profile.profile.defaultPlatform == .shorts)
        // The dock's Create for stays unpicked: the card follows the default until the creator picks a network there.
        #expect(scenario.ideaDraft.platform == nil)
    }

    @Test func nothingPickedLeavesTheProfileAsItWas() {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        scenario.model.applyChoices()
        #expect(scenario.profile.profile.niches.isEmpty && scenario.profile.profile.customTopics.isEmpty)
    }

    @Test func usingTheScriptMakesARealOneForThePlatform() {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        scenario.onboarding.platform = .youtube
        scenario.model.prepareScript()
        let created = scenario.model.keepScript()
        #expect(created?.platform == .youtube)
        #expect(scenario.library.scripts.count == 1)
        #expect(scenario.library.scripts.first?.text == scenario.model.script?.text)
    }

    @Test func finishingKeepsThePicksEndsTheFlightAndOpensScripts() {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        scenario.onboarding.toggle(.niche(.tech))
        scenario.presentation.selectedTab = .profile
        scenario.model.finish()
        #expect(scenario.onboarding.isCompleted)
        #expect(scenario.profile.profile.niches == [.tech])
        #expect(scenario.presentation.selectedTab == .scripts)
    }

    /// A flight closed at the permissions or the practice comes back where it was, with only its chapter kept: finishing it keeps the platform
    /// picked before (applied at 1.4), never TikTok, the default of a picker that wasn't on screen this time.
    @Test func finishingAResumedFlightKeepsThePlatformPickedBefore() {
        let scenario = make()
        defer { scenario.defaults.tearDown() }
        scenario.onboarding.platform = .youtube
        scenario.model.applyChoices()
        scenario.onboarding.step = .practice
        #expect(scenario.profile.profile.defaultPlatform == .youtube)
        // Cue closed and opened again: the chapter came back, the picks didn't.
        let resumed = OnboardingService(defaults: scenario.defaults.defaults)
        resumed.resolve(hasExistingContent: true)
        #expect(resumed.isResumed && resumed.step == .practice && resumed.platform == .tiktok)
        let model = OnboardingViewModel(
            onboarding: resumed, permissions: scenario.permissions, library: scenario.library, profile: scenario.profile,
            ideaDraft: scenario.ideaDraft, presentation: scenario.presentation
        )
        model.finish()
        #expect(resumed.isCompleted)
        #expect(scenario.profile.profile.defaultPlatform == .youtube)
    }

    @Test func profilesSavedBeforeCustomTopicsStillOpen() throws {
        let json = #"{"name":"Ana","niches":["food"]}"#
        let profile = try JSONDecoder().decode(CreatorProfile.self, from: Data(json.utf8))
        #expect(profile.customTopics.isEmpty && profile.niches == [.food])
        let round = try JSONDecoder().decode(CreatorProfile.self, from: JSONEncoder().encode(profile))
        #expect(round.voiceSchemaVersion == CreatorProfile.currentVoiceSchema, "what this build writes is of the current version")
        var expected = profile
        expected.voiceSchemaVersion = round.voiceSchemaVersion
        #expect(round == expected)
    }
}
