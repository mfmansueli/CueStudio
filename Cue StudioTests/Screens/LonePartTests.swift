//
//  LonePartTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// One part so far (`TakeParts.lonePart`, QA 18/12/2026): the camera says "Part 1 is in.", so Takes, the Scripts row and the reminders
/// show a video in parts ("1 part · 1 to record", Put together, Record what's left), never Ready to post. A whole take, two parts, a take
/// from before 1.0.3, an import and a take that read nothing read as they did.
@Suite("Lone part")
struct LonePartTests {
    private let script = ContinuationData.script()

    private func video(_ takes: [Take]) throws -> TakeVideo {
        let script = script
        return try #require(TakeLibraryFilter.videos(from: takes, script: { _ in script }).first)
    }

    @Test func onePartStoppedInsideTheScriptIsAVideoInParts() throws {
        let part = ContinuationData.take(1, of: script, until: "Segunda parte")
        #expect(TakeParts.lonePart(video: [part], script: script, isOn: true) != nil)
        let video = try video([part])
        #expect(video.isLonePart && video.isInParts)
        #expect(video.partsToRecord == 1)
        #expect(video.contentsLabel == "1 part · 1 to record")
        #expect(video.stage == .edit, "never Ready to post")
        #expect(video.nextStep == "Put together" && video.stageSentence == "Put together")
        #expect(video.offersRecordWhatsLeft && !video.offersBest)
        #expect(video.segments.map(\.isMissing) == [false, true])
        let line = ScriptRowLine(script: script, state: .recorded, takes: [part], hasDraft: { _ in false })
        #expect(line.values.dropFirst() == ["1 part", "In edit"])
    }

    /// Two tries of the first part: still one part, its words still to record.
    @Test func twoTriesOfTheFirstPartAreOnePart() throws {
        let tries = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, until: "Segunda parte"),
        ]
        let video = try video(tries)
        #expect(video.isLonePart && video.contentsLabel == "1 part · 1 to record" && video.stage == .edit)
    }

    @Test func aWholeTakeReadsAsBefore() throws {
        let whole = ContinuationData.take(1, of: script, until: nil)
        #expect(TakeParts.lonePart(video: [whole], script: script, isOn: true) == nil)
        let video = try video([whole])
        #expect(!video.isInParts && video.stage == .ready)
        #expect(video.holdsLabel == "1 take")
        #expect(ScriptRowLine(script: script, state: .recorded, takes: [whole], hasDraft: { _ in false }).values.dropFirst() == ["1 take", "Ready"])
    }

    @Test func twoPartsReadAsBefore() throws {
        let parts = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
        #expect(TakeParts.lonePart(video: parts, script: script, isOn: true) == nil)
        let video = try video(parts)
        #expect(!video.isLonePart && video.isInParts && video.contentsLabel == "2 parts · 1 to record" && video.stage == .edit)
    }

    /// A 1.0.2 whole take, a part after it in the same video (M11), and an imported video never become a lone part.
    @Test func olderTakesAndImportsNeverBecomeALonePart() throws {
        let old = ContinuationData.oldTake(1, of: script, share: 1)
        #expect(TakeParts.lonePart(video: [old], script: script, isOn: true) == nil)
        let afterOld = [old, ContinuationData.take(2, of: script, until: "Segunda parte")]
        #expect(TakeParts.lonePart(video: afterOld, script: script, isOn: true) == nil)
        #expect(try !video(afterOld).isLonePart)
        var imported = TestData.take(scriptID: nil, title: "Imported video", number: 1)
        imported.origin = .imported
        #expect(TakeParts.lonePart(video: [imported], script: nil, isOn: true) == nil)
        #expect(try !video([imported]).isInParts)
    }

    /// A take that read nothing (Voice in a silent room) is no part, here as on the camera.
    @Test func aTakeThatReadNothingIsNoPart() {
        let silent = ContinuationData.take(1, of: script, until: "Primeira parte")
        #expect(TakeParts.lonePart(video: [silent], script: script, isOn: true) == nil)
    }

    /// The creator's own reminder on a video with words still to record asks for them, in the campaign's words; parts with nothing left
    /// still say they are ready to put together.
    @Test func aReminderOnPartsWithWordsLeftAsksForThem() {
        let left = NotificationCopy.reminder(.take(UUID()), title: "", showsTitles: false, partsApart: true, partsToRecord: true)
        #expect(left.title == String(localized: "Record what’s left of your video"))
        #expect(left.body == String(localized: "Your parts are safe in Takes. Pick up where you stopped."))
        let apart = NotificationCopy.reminder(.take(UUID()), title: "", showsTitles: false, partsApart: true)
        #expect(apart.body == String(localized: "Here’s the reminder you set. Your parts are ready to put together."))
    }
}
