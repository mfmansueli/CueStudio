//
//  OtherTakesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What "Delete 2 other takes" may delete once the creator picked the best one: the versions left behind, never a part of a video nor a take
/// that holds work.
@Suite("OtherTakes")
struct OtherTakesTests {
    private func versions(_ count: Int = 3, best: Int? = 1) -> [Take] {
        let script = UUID()
        return (1...count).map { TestData.take(scriptID: script, number: $0, isBest: $0 == best) }
    }

    private func offered(_ video: [Take], besides best: UUID? = nil, script: Script? = nil, drafts: Set<UUID> = []) -> [Int] {
        OtherTakes.deletable(besides: best ?? video[0].id, in: video, script: script) { drafts.contains($0) }.map(\.number)
    }

    @Test func theVersionsLeftBehindAreOffered() {
        #expect(offered(versions()) == [2, 3])
    }

    @Test func aTakeAloneOffersNothing() {
        #expect(offered(versions(1)).isEmpty)
    }

    /// Without the star there is no choice made yet.
    @Test func nothingIsOfferedWhileNoneIsPicked() {
        #expect(offered(versions(best: nil)).isEmpty)
        #expect(offered(versions(best: 2)).isEmpty, "asked about a take that isn't the best")
    }

    @Test func aTakeWithAnEditLeftOpenIsLeftOut() {
        let video = versions()
        #expect(offered(video, drafts: [video[1].id]) == [3])
    }

    @Test func aTakeWithAnEditKeptWithDoneIsLeftOut() {
        var video = versions()
        video[2].isEdited = true
        video[2].edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        #expect(offered(video) == [2])
    }

    /// Captions an export heard live in `edit` without an edit of the creator's: that take is still a version left behind.
    @Test func captionsHeardByAnExportAreNoEdit() {
        var video = versions()
        video[1].edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        #expect(offered(video) == [2, 3])
    }

    /// Deleting a shared take would take the video out of the finished ones.
    @Test func aTakeSavedOrSharedIsLeftOut() {
        var video = versions()
        video[1].isExported = true
        #expect(offered(video) == [3])
    }

    /// Each take is a piece of the video: none goes, starred or not, put together or not.
    @Test func aVideoInPartsNeverOffers() {
        let script = ContinuationData.script()
        var video = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
        video[0].isBest = true
        #expect(offered(video, script: script).isEmpty)
        ContinuationData.putTogether(&video, holder: 0)
        #expect(offered(video, script: script).isEmpty, "put together, its tries stay the creator's to delete")
    }

    /// The first part of a script, recorded twice: there is more to record, and the next part is read after one of them.
    @Test func aFirstPartStillAloneNeverOffers() {
        let script = ContinuationData.script()
        var first = ContinuationData.take(1, of: script, until: "Segunda parte")
        first.isBest = true
        #expect(TakeParts.lonePart(video: [first], script: script) != nil)
        #expect(offered([first], script: script).isEmpty)
    }
}
