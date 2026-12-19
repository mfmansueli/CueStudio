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

    /// - Parameter draftSeen: drafts left open, by take, with the takes each has offered (`TakeEdit.partsSeen`; nil for a draft of a part
    ///   edited alone).
    private func video(_ takes: [Take], drafts: Set<UUID> = [], draftSeen: [UUID: [UUID]?] = [:]) throws -> TakeVideo {
        try #require(TakeLibraryFilter.videos(
            from: takes, hasDraft: { drafts.contains($0) || draftSeen.keys.contains($0) }, draftSeen: { draftSeen[$0] ?? nil }
        ).first)
    }

    @Test func partsNotTogetherAreInEditNeverToPick() throws {
        let video = try video(parts)
        #expect(video.isInParts && video.isApart && video.stage == .edit)
        #expect(video.parts.map(\.number) == [1, 2, 3] && video.best?.number == 1, "shown through its first part")
        #expect(video.duration == 90, "all its parts one after the other")
        #expect(video.opening?.number == 3, "a tap opens the newest part's review")
        #expect(video.takesLabel == "3 parts · 1 to record" && video.contentsLabel == "3 parts · 1 to record")
        #expect(video.segments.map(\.isMissing) == [false, false, false, true], "the end still to record, dashed")
        #expect(video.segments.map(\.seconds) == [30, 30, 30, 30])
        #expect(TakeMoment(video) == .putTogether, "To finish puts it under Put together")
    }

    /// A part trimmed or captioned alone (an edit that never offered the other parts) doesn't put the video together.
    @Test func aPartEditedAloneIsNotTogether() throws {
        var edited = parts
        edited[0].edit = TakeEdit(sourceDuration: edited[0].duration, aspect: edited[0].aspect)
        edited[0].isEdited = true
        let video = try video(edited)
        #expect(video.stage == .edit && video.isApart && video.holder == nil)
    }

    /// A part recorded after Done takes the video apart again, until the editor offers it.
    @Test func aPartRecordedAfterDoneIsApartAgain() throws {
        var together = Array(parts.prefix(2))
        ContinuationData.putTogether(&together, holder: 0)
        let all = together + [parts[2]]
        #expect(try video(all).isApart)
        var seen = all
        seen[0].edit?.partsSeen = all.map(\.id)
        #expect(try !video(seen).isApart)
    }

    @Test func onceAnEditPutsThemTogetherTheyGoOnAsAnyVideo() throws {
        var together = parts
        ContinuationData.putTogether(&together, holder: 1)
        together[1].duration = 75
        var video = try video(together)
        #expect(video.stage == .ready && !video.isApart && video.best?.number == 2 && video.duration == 75)
        video = try self.video(together, drafts: [together[1].id])
        #expect(video.stage == .edit)
        together[1].isExported = true
        #expect(try self.video(together).stage == .shared)
    }

    /// Played together in the editor and left with Back or Not yet (owner, 19/12/2026): the draft has every part, so the card reads as any
    /// open edit, "Edit" under Editing, "In edit" for VoiceOver. No take holds an edit yet: Save and Share still wait for Done.
    @Test func aDraftHoldingEveryPartReadsAsAnOpenEdit() throws {
        let parts = parts
        // As the editor writes it: the takes it offered, the one it is kept on aside.
        let video = try video(parts, draftSeen: [parts[1].id: [parts[0].id, parts[2].id]])
        #expect(video.stage == .edit && video.draftHoldsParts && !video.waitsToBePutTogether)
        #expect(video.isApart && video.holder == nil, "sharing waits for Done")
        #expect(video.nextStep == String(localized: "Edit") && TakeMoment(video) == .editing)
        #expect(video.stageSentence == TakeStage.edit.sentence)
        #expect(video.duration == 90, "the parts' length until Done")
    }

    /// A draft that doesn't have every part playing: one part edited alone, some of the parts, or parts put together before another part
    /// was recorded. Still "Put together", under Put together.
    @Test func aDraftMissingAPartReadsPutTogether() throws {
        let parts = parts
        let drafts: [[UUID: [UUID]?]] = [
            [parts[0].id: nil],
            [parts[0].id: [parts[1].id]],
            [parts[2].id: [parts[1].id]],
        ]
        for draft in drafts {
            let video = try video(parts, draftSeen: draft)
            #expect(video.stage == .edit && !video.draftHoldsParts && video.waitsToBePutTogether)
            #expect(video.nextStep == String(localized: "Put together") && TakeMoment(video) == .putTogether)
            #expect(video.stageSentence == String(localized: "Put together"))
        }
        // A part recorded after the draft had them all.
        let earlier = Array(parts.prefix(2))
        #expect(try video(earlier, draftSeen: [earlier[0].id: [earlier[1].id]]).draftHoldsParts)
        let later = try video(parts, draftSeen: [earlier[0].id: [earlier[1].id]])
        #expect(later.waitsToBePutTogether && TakeMoment(later) == .putTogether)
    }

    /// Done saves the edit on the take: as before, a draft opened on it again is an open edit, and none reads Ready to post.
    @Test func doneIsAsBeforeWithOrWithoutADraft() throws {
        var together = parts
        ContinuationData.putTogether(&together, holder: 0)
        let saved = try video(together)
        #expect(!saved.isApart && !saved.draftHoldsParts && saved.nextStep == String(localized: "Post") && TakeMoment(saved) == .ready)
        let reopened = try video(together, draftSeen: [together[0].id: together.map(\.id)])
        #expect(!reopened.draftHoldsParts && reopened.nextStep == String(localized: "Edit") && TakeMoment(reopened) == .editing)
    }

    /// VoiceOver reads the step the tag shows, "Put together", never "In edit" for parts nobody opened in the editor yet.
    @Test func apartReadsPutTogether() throws {
        let video = try video(parts)
        #expect(video.stageSentence == String(localized: "Put together"))
        var together = parts
        ContinuationData.putTogether(&together, holder: 1)
        #expect(try self.video(together).stageSentence == TakeStage.ready.sentence)
    }

    /// The list row's badge is the video's length (all its parts), never the part it is shown through, and it has no star.
    @Test func listRowShowsWholeLengthForParts() throws {
        var starred = parts
        starred[0].isBest = true
        let video = try video(starred)
        #expect(video.duration == 90 && video.best?.duration == 30)
        #expect(!video.offersBest, "a video in parts has no best take of its own")
    }

    /// Put together, the menu has no Mark as best and keeps Record what's left while words are still to record.
    @Test func partsTogetherMenuHasNoMarkBest() throws {
        var together = parts
        ContinuationData.putTogether(&together, holder: 1)
        let video = try video(together)
        #expect(!video.isApart && video.isInParts)
        #expect(!video.offersBest)
        #expect(video.offersRecordWhatsLeft, "the end of the script is still to record")
        let whole = try self.video(parts + [ContinuationData.take(4, of: script, from: "Última parte", until: nil)])
        #expect(!whole.offersRecordWhatsLeft)
        let single = try self.video([ContinuationData.take(1, of: script, until: nil)])
        #expect(single.offersBest && !single.offersRecordWhatsLeft)
    }

    @Test func theWholeScriptHasNothingToRecord() throws {
        let video = try video(parts + [ContinuationData.take(4, of: script, from: "Última parte", until: nil)])
        #expect(video.takesLabel == "4 parts · 2:00" && !video.segments.contains(where: \.isMissing))
    }

    /// A part left out in the middle goes where it belongs, as long as the parts are on average.
    @Test func aGapInTheMiddleIsDashedWhereItBelongs() {
        let parts = [TestData.take(scriptID: nil, number: 1), TestData.take(scriptID: nil, number: 3)]
        var long = parts[1]
        long.duration = 50
        let segments = TakeVideo.segments(of: [parts[0], long], missingAt: [1])
        #expect(segments == [.init(seconds: 30, isMissing: false), .init(seconds: 40, isMissing: true), .init(seconds: 50, isMissing: false)])
    }

    /// The first test of every stage: whole takes are versions to pick from, as before.
    @Test func wholeTakesStayAsTheyWere() throws {
        let whole = [ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: nil)]
        let video = try video(whole)
        #expect(!video.isInParts && video.stage == .pick && video.takesLabel == "2 takes" && video.best?.number == 2)
        // What it holds and how long its best take plays.
        let length = DurationText.clock(try #require(video.duration))
        #expect(video.contentsLabel == "2 takes · \(length)" && video.segments.isEmpty)
        #expect(try self.video([whole[0]]).contentsLabel.hasPrefix("1 take · "))
        #expect(TakeStage(takes: whole, hasDraft: { _ in false }) == .pick)
    }
}
