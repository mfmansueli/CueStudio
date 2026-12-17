//
//  ReviewPartsStateTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The review's four states for a take (`ReviewPartsState`): whole, more to read, parts apart, parts together.
@Suite("ReviewPartsState")
struct ReviewPartsStateTests {
    private let script = ContinuationData.script()

    private func state(of take: Take, among takes: [Take], together: Bool = false) -> ReviewPartsState {
        ReviewPartsState(take: take, parts: TakeParts(of: take, among: takes, script: script), isPutTogether: together)
    }

    /// The first test of every stage: a take of the whole script is the review as it always was.
    @Test func aWholeTakeIsTheReviewAsAlways() {
        let takes = [ContinuationData.take(2, of: script, until: nil), ContinuationData.take(1, of: script, until: nil)]
        let state = state(of: takes[0], among: takes)
        #expect(state.stage == .whole)
        #expect(state.placeLabel == nil && state.isInVideo == nil)
    }

    @Test func oneTakeWithMoreToReadOffersTheNextPart() {
        let take = ContinuationData.take(1, of: script, until: "Segunda parte")
        let state = state(of: take, among: [take])
        #expect(state.stage == .moreToRead)
        #expect(state.placeLabel == nil)
    }

    @Test func partsApartSayWhereEachTryStands() {
        let first = ContinuationData.take(1, of: script, until: "Segunda parte")
        let second = ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte")
        let again = ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte")
        let takes = [again, second, first]
        let newest = state(of: again, among: takes)
        #expect(newest.stage == .apart && newest.partCount == 2 && newest.toRecord == 1)
        #expect(newest.placeLabel == "PART 2 · TRY 2 OF 2")
        #expect(newest.isInVideo == true, "the newest try plays without a star")
        let older = state(of: second, among: takes)
        #expect(older.placeLabel == "PART 2 · TRY 1 OF 2" && older.isInVideo == false)
        #expect(state(of: first, among: takes).placeLabel == "PART 1")
        #expect(newest.duration == first.duration + again.duration)
    }

    @Test func anEditPutsThemTogether() {
        let takes = [
            ContinuationData.take(2, of: script, from: "Segunda parte", until: nil),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
        let state = state(of: takes[0], among: takes, together: true)
        #expect(state.stage == .together && state.toRecord == 0)
    }
}
