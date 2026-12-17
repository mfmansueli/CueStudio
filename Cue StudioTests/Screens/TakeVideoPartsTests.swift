//
//  TakeVideoPartsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video recorded in parts in Takes: never to pick, "In edit" until an edit puts it together, its parts and length on the card.
@Suite("TakeVideo in parts")
struct TakeVideoPartsTests {
    private let script = ContinuationData.script()

    private var parts: [Take] {
        [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Terceira parte", until: "Última parte"),
        ]
    }

    private func video(_ takes: [Take], drafts: Set<UUID> = []) throws -> TakeVideo {
        try #require(TakeLibraryFilter.videos(from: takes, hasDraft: { drafts.contains($0) }).first)
    }

    @Test func partsNotTogetherAreInEditNeverToPick() throws {
        let video = try video(parts)
        #expect(video.isInParts && video.isApart && video.stage == .edit)
        #expect(video.parts.map(\.number) == [1, 2, 3] && video.best?.number == 1, "shown through its first part")
        #expect(video.duration == 90, "all its parts one after the other")
        #expect(video.opening?.number == 3, "a tap opens the newest part's review")
        #expect(video.takesLabel == "3 parts · 1:30 · 1 to record")
        let next = try #require(TakePipeline(videos: [video]).next)
        #expect(next.stage == .edit && next.video.isApart)
        #expect(String(localized: "Edit video · \(next.video.parts.count) parts") == "Edit video · 3 parts")
    }

    @Test func onceAnEditPutsThemTogetherTheyGoOnAsAnyVideo() throws {
        var together = parts
        together[1].isEdited = true
        together[1].duration = 75
        var video = try video(together)
        #expect(video.stage == .ready && !video.isApart && video.best?.number == 2 && video.duration == 75)
        video = try self.video(together, drafts: [together[1].id])
        #expect(video.stage == .edit)
        together[1].isExported = true
        #expect(try self.video(together).stage == .shared)
    }

    @Test func theWholeScriptHasNothingToRecord() throws {
        let video = try video(parts + [ContinuationData.take(4, of: script, from: "Última parte", until: nil)])
        #expect(video.takesLabel == "4 parts · 2:00")
    }

    /// The first test of every stage: whole takes are versions to pick from, as before.
    @Test func wholeTakesStayAsTheyWere() throws {
        let whole = [ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: nil)]
        let video = try video(whole)
        #expect(!video.isInParts && video.stage == .pick && video.takesLabel == "2 takes" && video.best?.number == 2)
        #expect(TakeStage(takes: whole, hasDraft: { _ in false }) == .pick)
    }
}
