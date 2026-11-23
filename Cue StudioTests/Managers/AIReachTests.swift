//
//  AIReachTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The places that once asked only for Apple Intelligence follow the chosen writer (DESIGN_PROJECT §57), each with its own question: writing
/// an idea, the voice's "needs Apple Intelligence" box, and the voice at work (✦ Preview, the next question, the tips). The four states of the
/// iPad audit: (a) Apple Intelligence; (b) (a) with Ultra AI offered; (c) a device that can't run Apple Intelligence with Ultra AI offered;
/// (d) Apple Intelligence off, getting ready or a language it doesn't write.
@MainActor
@Suite("AI reach")
struct AIReachTests {
    // MARK: - Writing an idea

    @Test func withAppleIntelligenceAPlaceWritesAsItsOwnCheckSays() {
        let apple = AIReach(apple: true)
        #expect(apple.writes(appleCan: true))
        // (a)/(b) with a language Apple Intelligence can't draft: the place's own check says no, and nothing else writes.
        #expect(!apple.writes(appleCan: false))
    }

    /// (c) and (d) with Ultra AI chosen: the idea is written, whatever Apple Intelligence says.
    @Test func ultraChosenWritesWithoutAppleIntelligence() {
        let ultra = AIReach(apple: false, ultraReady: true, writesWithUltra: true)
        #expect(ultra.writes(appleCan: false))
        #expect(AIReach(apple: true, ultraReady: true, writesWithUltra: true).writes(appleCan: false))
    }

    /// Ultra AI allowed but Apple Intelligence picked on the chip, or only invited: the place's own check decides.
    @Test func ultraAllowedOrInvitingButNotChosenLeavesItToTheCheck() {
        #expect(!AIReach(apple: false, ultraReady: true, writesWithUltra: false).writes(appleCan: false))
        #expect(!AIReach(apple: false, ultraInvites: true).writes(appleCan: false))
    }

    // MARK: - The voice's box

    @Test func theVoiceBoxShowsOnlyWhenNothingCanUseTheVoice() {
        // (a)/(b): Apple Intelligence uses it.
        #expect(!AIReach(apple: true).voiceNeedsApple)
        #expect(!AIReach(apple: true, ultraInvites: true).voiceNeedsApple)
        // (c) before allowing: the invitation is the answer while it shows.
        #expect(!AIReach(apple: false, ultraInvites: true).voiceNeedsApple)
        // (c) allowed, chosen or not.
        #expect(!AIReach(apple: false, ultraReady: true).voiceNeedsApple)
        #expect(!AIReach(apple: false, ultraReady: true, writesWithUltra: true).voiceNeedsApple)
        // (d) without Ultra, or the invitation closed: true, the box says so.
        #expect(AIReach(apple: false).voiceNeedsApple)
    }

    // MARK: - The voice at work

    @Test func previewCardAndTipsNeedAnAIThatUsesTheVoice() {
        #expect(AIReach(apple: true).usesVoice)
        #expect(AIReach(apple: false, ultraReady: true).usesVoice)
        // Only invited: the voice isn't used yet, so no preview, question or tip.
        #expect(!AIReach(apple: false, ultraInvites: true).usesVoice)
        #expect(!AIReach(apple: false).usesVoice)
    }

    // MARK: - From the app's services

    /// The convenience reads each service: Apple Intelligence from `AIStatus`, Ultra AI's permission and invitation from its service, the
    /// writer from the dock's chip.
    @Test func itReadsTheServicesAsTheyAreNow() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let writer = FakeScriptWriter()
        writer.isAvailable = false
        writer.writingFailureToReturn = .deviceNotSupported
        let consent = UltraConsentService(defaults: defaults.defaults)
        let invite = UltraInviteService(defaults: defaults.defaults)
        invite.appleCantRunHere = { true }
        let ultra = UltraScriptService(
            client: FakeUltraModelClient(), consent: consent, budget: UltraCallBudget(defaults: defaults.defaults), invite: invite
        )
        let ideaDraft = IdeaDraftService()
        let starter = ScriptStarter(
            library: ScriptLibraryService(repository: FakeScriptRepository(), now: { TestData.now }),
            profile: CreatorProfileService(defaults: defaults.defaults), languages: TestData.languages(defaults: defaults.defaults),
            presentation: PresentationService(), ideaDraft: ideaDraft, transition: IdeaTransitionService(), writer: writer, ultra: ultra,
            toast: ToastService()
        )
        let status = AIStatus(writer: writer)

        // (c), not allowed yet: invited from the first visit; the box steps aside for the invitation, nothing writes yet.
        var reach = AIReach(aiStatus: status, ultra: ultra, starter: starter)
        #expect(reach == AIReach(apple: false, ultraReady: false, ultraInvites: true, writesWithUltra: false))
        #expect(!reach.voiceNeedsApple && !reach.usesVoice && !reach.writes(appleCan: false))

        // (c), allowed and chosen: Ultra AI writes and carries the voice.
        consent.grant()
        starter.choose(.ultra)
        reach = AIReach(aiStatus: status, ultra: ultra, starter: starter)
        #expect(reach == AIReach(apple: false, ultraReady: true, ultraInvites: false, writesWithUltra: true))
        #expect(!reach.voiceNeedsApple && reach.usesVoice && reach.writes(appleCan: false))
        #expect(starter.dockDrafting.isAvailable)

        // (c), closed without allowing: the box comes back, true.
        consent.revoke()
        invite.close()
        reach = AIReach(aiStatus: status, ultra: ultra, starter: starter)
        #expect(reach.voiceNeedsApple && !reach.usesVoice && !reach.writes(appleCan: false))
    }
}
