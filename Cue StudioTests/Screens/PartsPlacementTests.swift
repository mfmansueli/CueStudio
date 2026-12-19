//
//  PartsPlacementTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A part recorded after the video was put together: where it goes in, and which parts are new at all.
@Suite("PartsPlacement")
struct PartsPlacementTests {
    @Test func aNewPartGoesInAtItsPlaceInTheScript() {
        #expect(PartsPlacement.index(for: 2, among: [0, 1, 3]) == 2)
        #expect(PartsPlacement.index(for: 0, among: [1, 2]) == 0)
        #expect(PartsPlacement.index(for: 3, among: [0, 1, 2]) == Int.max, "after the last")
        // Clips cut from one part, and a photo between them, keep the order.
        #expect(PartsPlacement.index(for: 1, among: [0, 0, nil, 2]) == 3)
    }

    @Test func onceTheCreatorReorderedItGoesAtTheEnd() {
        #expect(PartsPlacement.index(for: 1, among: [2, 0, 3]) == Int.max)
    }

    @Test func onlyPartsNeverOfferedAreNew() throws {
        let script = ContinuationData.script()
        let takes = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Terceira parte", until: "Última parte"),
            ContinuationData.take(4, of: script, from: "Última parte", until: nil),
        ]
        let video = TakeParts(of: try #require(takes.last), among: takes.reversed(), script: script, isOn: true)
        let new = PartsPlacement.newParts(of: video, playing: [takes[0].id, takes[3].id], seen: [takes[1].id])
        #expect(new.map(\.take.number) == [3], "part two was offered and taken out: it never comes back")
        #expect(new.first?.position == 2)
    }

    /// A newer try at a part in the edit is offered, never brought in; a part with no take in the edit is new, not a try.
    @Test func aNewerTryAtAPartInTheEditIsOffered() throws {
        let script = ContinuationData.script()
        let takes = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(4, of: script, from: "Terceira parte", until: "Última parte"),
        ]
        let video = TakeParts(of: try #require(takes.last), among: takes.reversed(), script: script, isOn: true)
        let playing = Set([takes[0].id, takes[1].id])
        #expect(PartsPlacement.newParts(of: video, playing: playing, seen: playing).map(\.take.number) == [4])
        #expect(PartsPlacement.newTries(of: video, playing: playing, seen: playing) == [takes[2].id])
        #expect(PartsPlacement.newTries(of: video, playing: playing, seen: playing.union([takes[2].id])).isEmpty, "offered once")
    }
}
