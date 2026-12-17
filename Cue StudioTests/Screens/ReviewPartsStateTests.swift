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
        #expect(state.place == nil && state.isInVideo == nil)
    }

    @Test func oneTakeWithMoreToReadOffersTheNextPart() {
        let take = ContinuationData.take(1, of: script, until: "Segunda parte")
        let state = state(of: take, among: [take])
        #expect(state.stage == .moreToRead)
        #expect(state.place == nil)
    }

    @Test func partsApartSayWhereEachTryStands() {
        let first = ContinuationData.take(1, of: script, until: "Segunda parte")
        let second = ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte")
        let again = ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte")
        let takes = [again, second, first]
        let newest = state(of: again, among: takes)
        #expect(newest.stage == .apart && newest.partCount == 2 && newest.toRecord == 1)
        #expect(newest.place == .init(part: 2, attempt: 2, attempts: 2))
        #expect(newest.isInVideo == true, "the newest try plays without a star")
        let older = state(of: second, among: takes)
        #expect(older.place == .init(part: 2, attempt: 1, attempts: 2) && older.isInVideo == false)
        #expect(state(of: first, among: takes).place == .init(part: 1, attempt: 1, attempts: 1))
        #expect(newest.duration == first.duration + again.duration)
    }

    @Test func anEditPutsThemTogether() {
        let takes = [
            ContinuationData.take(2, of: script, from: "Segunda parte", until: nil),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
        let state = state(of: takes[0], among: takes, together: true)
        #expect(state.stage == .together && state.toRecord == 0)
        let edited = ReviewPartsState(
            take: takes[0], parts: TakeParts(of: takes[0], among: takes, script: script), isPutTogether: true, editedDuration: 41
        )
        #expect(edited.duration == 41, "the edit's length, not its parts' again")
    }

    /// Words a try that doesn't play says are not to record: Next part doesn't show for them.
    @Test func nextPartHiddenWhenGapIsHeld() {
        // A retry that began a sentence later: the sentence it lost is the first take's, only the rest is still to record.
        let first = ContinuationData.take(1, of: script, until: "Segunda parte")
        let later = ContinuationData.take(2, of: script, from: "Todo vídeo bom", until: "Eu gravo perto")
        let takes = [later, first]
        let parts = TakeParts(of: later, among: takes, script: script)
        #expect(parts.missing.count == 2 && parts.missing.first?.heldBy.map(\.number) == [1])
        #expect(state(of: later, among: takes).toRecord == 1)
    }
}
