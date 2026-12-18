//
//  TakeLibraryPartsStarTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A star in a video recorded in parts is its part's: each part keeps its chosen try. A video of whole takes keeps one star.
@MainActor
@Suite("TakeLibraryService stars in parts")
struct TakeLibraryPartsStarTests {
    private let script = ContinuationData.script()

    private func take(_ number: Int, from start: String? = nil, until stop: String?) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop)
    }

    private func service(_ takes: [Take]) -> TakeLibraryService {
        let service = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        service.load()
        return service
    }

    private func starred(_ service: TakeLibraryService) -> [Int] {
        service.takes.filter(\.isBest).map(\.number).sorted()
    }

    @Test func eachPartKeepsItsOwnStar() {
        let takes = [
            take(1, until: "Segunda parte"), take(2, until: "Segunda parte"),
            take(3, from: "Segunda parte", until: "Terceira parte"), take(4, from: "Segunda parte", until: "Terceira parte"),
        ]
        let service = service(takes)
        service.setBest(takes[0].id, isBest: true, script: script)
        service.setBest(takes[2].id, isBest: true, script: script)
        #expect(starred(service) == [1, 3], "one in each part")
        service.setBest(takes[1].id, isBest: true, script: script)
        #expect(starred(service) == [2, 3], "the other try of the first part loses it, the second part keeps its own")
        let video = service.parts(of: takes[0], script: script)
        #expect(video.parts.map(\.take.number) == [2, 3] && video.parts.allSatisfy { $0.reason == .picked })
        service.setBest(takes[2].id, isBest: false, script: script)
        #expect(starred(service) == [2])
    }

    /// The first test of every stage: whole takes keep one star for the video.
    @Test func wholeTakesKeepOneStar() {
        let takes = [take(1, until: nil), take(2, until: nil), take(3, until: nil)]
        let service = service(takes)
        service.setBest(takes[0].id, isBest: true, script: script)
        service.setBest(takes[2].id, isBest: true, script: script)
        #expect(starred(service) == [3])
        service.setBest(takes[1].id, isBest: true)
        #expect(starred(service) == [2])
    }

    /// What reads the stars still says the truth for a video in parts: never to pick, never "Pick your best take".
    @Test func whatReadsTheStarsSaysTheTruth() {
        let takes = [take(1, until: "Segunda parte"), take(2, from: "Segunda parte", until: "Terceira parte")]
        let service = service(takes)
        service.setBest(takes[0].id, isBest: true, script: script)
        let video = service.takes
        #expect(TakeStage(video: video, hasDraft: { _ in false }, script: script) == .edit)
        #expect(TakeStage(video: video, hasDraft: { _ in false }) == .edit, "without the script, from the text its takes read")
        #expect(TakeLibraryFilter.videos(from: video).first?.stage == .edit)
        #expect(FirstCelebration.recordedVideos(in: video) == 1)
    }
}
