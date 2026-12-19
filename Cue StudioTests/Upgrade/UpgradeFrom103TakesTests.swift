//
//  UpgradeFrom103TakesTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The Takes tab, the recorder and the reminders read a 1.0.3 library as 1.0.3 did: the same cards with the same ids, stages and best
/// takes (`upgrade-1.0.3-shown.json`, what 1.0.3 itself showed), no take of 1.0.3 is a part of a video in parts, and a take stopped inside
/// its script is a take as it was, never a lone part. Takes recorded now on a 1.0.3 video join it without losing a take or a star.
@MainActor
@Suite("Upgrade from 1.0.3: Takes")
struct UpgradeFrom103TakesTests {
    private typealias Fixture = Upgrade103Fixture

    private struct ShownVideo: Decodable {
        let id: String
        let stage: Int
        let takes: [UUID]
        let best: String
        let takesLabel: String
        let title: String
    }

    private struct ShownTake: Decodable {
        let id: UUID
        let video: String
        let project: String
    }

    /// What 1.0.3's Takes showed for the fixture (`upgrade-1.0.3-shown.json`).
    private struct Shown: Decodable {
        let videos: [ShownVideo]
        let takes: [ShownTake]
        let voyage: [Int]
    }

    private struct Library {
        let scripts: [Script]
        let takes: [Take]
        let drafts: Set<UUID>

        func script(_ id: UUID) -> Script? { scripts.first { $0.id == id } }
        func take(_ number: Int) -> Take? { takes.first { $0.id == Fixture.id(number) } }
        func videos(_ takes: [Take]? = nil) -> [TakeVideo] {
            TakeLibraryFilter.videos(from: takes ?? self.takes, hasDraft: { drafts.contains($0) }, script: script)
        }
    }

    private func library() throws -> Library {
        let scripts = try JSONDecoder.library.decode(ScriptLibrarySnapshot.self, from: Fixture.data("scripts")).scripts
        let takes = try JSONDecoder.library.decode([Take].self, from: Fixture.data("takes"))
        return Library(scripts: scripts, takes: takes, drafts: [Fixture.id(203), Fixture.id(204)])
    }

    private func shown() throws -> Shown {
        try JSONDecoder().decode(Shown.self, from: Fixture.data("shown"))
    }

    @Test func takesShowsTheCards1_0_3Showed() throws {
        let library = try library()
        let before = try shown().videos
        let videos = library.videos()
        #expect(videos.map(\.id) == before.map(\.id))
        #expect(videos.map { $0.stage.rawValue } == before.map(\.stage))
        #expect(videos.map { $0.takes.map(\.id) } == before.map(\.takes))
        #expect(videos.map { $0.best?.id.uuidString ?? "" } == before.map(\.best))
        #expect(videos.map { $0.opening?.id.uuidString ?? "" } == before.map(\.best), "a tap opens the take 1.0.3 opened")
        #expect(videos.map { $0.takesLabel ?? "" } == before.map(\.takesLabel))
        #expect(videos.map(\.title) == before.map(\.title))
        #expect(videos.allSatisfy { !$0.isInParts && !$0.isLonePart && $0.parts.isEmpty && $0.partsToRecord == 0 })
    }

    @Test func everyTakeKeepsItsVideoAndProject() throws {
        let library = try library()
        for before in try shown().takes {
            let take = try #require(library.takes.first { $0.id == before.id })
            #expect(take.videoKey.id == before.video)
            #expect(ProjectKey.of(take: take) == before.project)
        }
        let cards = try shown().videos.count
        #expect(TakeVideoKey.count(in: library.takes) == cards)
    }

    /// Product review's only take stopped a fifth of the way into its script, and the first take of the morning routine stopped early too:
    /// in 1.0.3 these are takes like any other. Nothing says what they read, so they are never a lone part, never "1 part · 1 to record",
    /// and the recorder starts the next take at the top, as 1.0.3 did.
    @Test func aTakeStoppedInsideItsScriptIsNoLonePart() throws {
        let library = try library()
        for (number, scriptNumber) in [(203, 102), (202, 101)] {
            let take = try #require(library.take(number))
            let script = try #require(library.script(Fixture.id(scriptNumber)))
            let video = take.videoKey.takes(in: library.takes)
            #expect(TakeParts.lonePart(video: video, script: script, isOn: true) == nil)
            #expect(TakeParts(video: video, script: script) == nil)
            let parts = TakeParts(of: take, among: library.takes, script: script, isOn: true)
            #expect(!parts.isInParts && parts.next == nil && parts.missing.isEmpty, "nothing asks for the rest of the script")
            #expect(TakeParts.start(of: take, in: script) == nil, "a Retake starts at the top")
            var left = TakesLeftToRecord()
            let offersContinue = left.answer(for: script, takes: library.takes)
            #expect(!offersContinue, "no Continue on the script's page")
        }
        #expect(!VoyageProgress.hasVideoInParts(library.takes, script: library.script))
    }

    @Test func theFirstVoyageCountsTheSameSteps() throws {
        let library = try library()
        let progress = VoyageProgress(
            scripts: library.scripts.count, takes: library.takes, shares: 0, marks: VoyageMarks(stage: .active), script: library.script
        )
        let before = try shown().voyage
        #expect(progress.done.map(\.rawValue).sorted() == before)
    }

    // MARK: - Takes recorded now on a 1.0.3 video

    /// A take of this build that reads from the top and stops at `stop` (nil: the end), recorded `minutes` after the 1.0.3 takes, into the
    /// video those takes are in, as the recorder files it (`TakeVideoKey.current`).
    private func newTake(_ number: Int, of script: Script, from start: String? = nil, until stop: String?, minutes: Double, in library: Library) -> Take {
        var take = ContinuationData.take(number, of: script, from: start, until: stop)
        take.part = TakePart(video: TakeVideoKey.current(ofScript: script.id, platform: script.platform, in: library.takes).video ?? UUID())
        take.recordedAt = Date(timeIntervalSince1970: 1_797_000_000).addingTimeInterval(minutes * 60)
        return take
    }

    /// The morning routine's 1.0.3 video (a take stopped early, a whole one starred) and one take recorded now that stops halfway: it joins
    /// that video, the video goes back to "pick" (a take after the star, as in 1.0.3), and no take or star is lost.
    @Test func aTakeRecordedNowJoinsThe1_0_3Video() throws {
        let library = try library()
        let script = try #require(library.script(Fixture.id(101)))
        let starred = try #require(library.take(201))
        let now = newTake(3, of: script, until: "Sem celular na primeira meia hora", minutes: 1, in: library)
        #expect(now.videoKey == starred.videoKey && now.videoKey.id == starred.videoKey.id)
        let takes = library.takes + [now]
        let video = try #require(library.videos(takes).first { $0.id == starred.videoKey.id })
        #expect(Set(video.takes.map(\.id)) == [Fixture.id(201), Fixture.id(202), now.id])
        #expect(!video.isInParts && !video.isLonePart)
        #expect(video.stage == .pick && video.best?.id == now.id && video.starred?.id == starred.id)
        #expect(library.videos(takes).count == library.videos().count, "no new card")
    }

    /// Two parts recorded now after a whole 1.0.3 take: the 1.0.3 takes stay in the video, with their star, whatever the parts make of it.
    @Test func partsRecordedNowKeepThe1_0_3Takes() throws {
        let library = try library()
        let script = try #require(library.script(Fixture.id(101)))
        let first = newTake(3, of: script, until: "Às sete eu saio", minutes: 1, in: library)
        let second = newTake(4, of: script, from: "Às sete eu saio", until: nil, minutes: 2, in: library)
        let takes = library.takes + [first, second]
        let video = try #require(library.videos(takes).first { $0.id == first.videoKey.id })
        #expect(Set(video.takes.map(\.id)) == [Fixture.id(201), Fixture.id(202), first.id, second.id])
        #expect(video.takes.first { $0.id == Fixture.id(201) }?.isBest == true)
        let service = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        service.load()
        service.setBest(first.id, isBest: true, script: script)
        #expect(service.takes.first { $0.id == Fixture.id(211) }?.isBest == false, "the Reels video is another video")
        #expect(service.takes.count == takes.count)
    }
}
