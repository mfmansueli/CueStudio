//
//  ProjectCampaignsPartsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video recorded in parts in the project nudges: put together from its review, in its own words; each video of a script its own project.
@Suite("ProjectCampaigns in parts")
struct ProjectCampaignsPartsTests {
    private typealias Fixtures = NotificationFixtures
    private let monday = NotificationFixtures.monday
    private let longAgo = NotificationFixtures.monday - NotificationFixtures.days(365)

    private func candidates(_ facts: NotificationFacts) -> [CampaignCandidate] {
        ProjectCampaigns.candidates(facts: facts, startedAt: longAgo, policy: .standard)
    }

    private func part(of script: NotificationFacts.ScriptFact, at hours: Double, apart: Int, video: UUID? = nil) -> NotificationFacts.TakeFact {
        var take = Fixtures.take(scriptID: script.id, recordedAt: monday + Fixtures.hours(hours), stage: .edit)
        take.video = video ?? TakeVideoKey.firstVideo(of: script.id, platform: take.platform)
        take.partsApart = apart
        return take
    }

    @Test func partsNotPutTogetherOpenTheirReviewInTheirOwnWords() throws {
        let script = Fixtures.script(.recorded)
        var facts = NotificationFacts(now: monday)
        facts.scripts = [script]
        facts.takes = [part(of: script, at: 0, apart: 3), part(of: script, at: 1, apart: 3), part(of: script, at: 2, apart: 3)]
        let found = try #require(candidates(facts).first)
        #expect(found.campaign == .recordingToFinish && found.projectKey == ProjectKey.script(script.id))
        #expect(found.destination == .takeReview(facts.takes[2].id), "the review of the newest part, never one part alone in the editor")
        #expect(found.subject == .parts(count: 3))
        let words = NotificationCopy.content(for: found.subject, showsTitles: false)
        #expect(words.title == String(localized: "Your \(3) parts are safe in Takes"))
        #expect(words.body == String(localized: "Put them together in one tap, then share."))
    }

    /// Two days off with the script's end not recorded yet: the reminder asks for what is left, never to put half a video together and share it.
    @Test func partsStillToRecordAskForThemNotToShare() throws {
        let script = Fixtures.script(.recorded)
        var facts = NotificationFacts(now: monday)
        facts.scripts = [script]
        facts.takes = [part(of: script, at: 0, apart: 2), part(of: script, at: 1, apart: 2)]
        for index in facts.takes.indices { facts.takes[index].partsToRecord = 1 }
        let found = try #require(candidates(facts).first)
        #expect(found.destination == .takeReview(facts.takes[1].id), "the review, whose Next part records what is left")
        #expect(found.subject == .partsToRecord)
        let words = NotificationCopy.content(for: found.subject, showsTitles: false)
        #expect(words.title == String(localized: "Record what’s left of your video"))
        #expect(!words.body.localizedCaseInsensitiveContains("share"))
    }

    @Test func anEditLeftOpenIsStillFinishedWhereItWas() throws {
        let script = Fixtures.script(.recorded)
        var facts = NotificationFacts(now: monday)
        facts.scripts = [script]
        var edited = part(of: script, at: 0, apart: 2)
        edited.draftSavedAt = monday + Fixtures.hours(3)
        facts.takes = [edited, part(of: script, at: 1, apart: 2)]
        let found = try #require(candidates(facts).first)
        #expect(found.destination == .takeEditor(edited.id, tool: nil))
    }

    /// "New video": the first one was shared, the second still has its own nudge.
    @Test func eachVideoOfAScriptIsAProjectOfItsOwn() throws {
        let script = Fixtures.script(.recorded)
        var first = part(of: script, at: 0, apart: 0)
        first.stage = .shared
        first.isExported = true
        let newVideo = UUID()
        var facts = NotificationFacts(now: monday)
        facts.scripts = [script]
        facts.takes = [first, part(of: script, at: 1, apart: 2, video: newVideo), part(of: script, at: 2, apart: 2, video: newVideo)]
        let found = candidates(facts)
        #expect(found.map(\.projectKey) == [ProjectKey.video(newVideo)])
        #expect(found.first?.subject == .parts(count: 2))
    }

    /// The first test of every stage: takes from before (no video id) and whole takes keep the script's one project and today's words.
    @Test func wholeTakesSayWhatTheySaid() throws {
        let script = Fixtures.script(.recorded)
        var facts = NotificationFacts(now: monday)
        facts.scripts = [script]
        facts.takes = [Fixtures.take(scriptID: script.id, stage: .edit), Fixtures.take(scriptID: script.id, platform: .reels)]
        var withID = Fixtures.take(scriptID: script.id, platform: .youtube)
        withID.video = TakeVideoKey.firstVideo(of: script.id, platform: .youtube)
        facts.takes.append(withID)
        let found = candidates(facts)
        #expect(found.count == 1 && found.first?.projectKey == ProjectKey.script(script.id))
        #expect(found.first?.subject == .project(.recordingToFinish, title: script.title, network: nil))
    }

    @Test func aReminderOnPartsSaysSo() {
        let words = NotificationCopy.reminder(.take(UUID()), title: "", showsTitles: false, partsApart: true)
        #expect(words.title == String(localized: "Back to your video"))
        #expect(words.body == String(localized: "Here’s the reminder you set. Your parts are ready to put together."))
        let take = NotificationCopy.reminder(.take(UUID()), title: "", showsTitles: false)
        #expect(take.title == String(localized: "Back to your take"))
    }
}
