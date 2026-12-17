//
//  TakeVideoKeyTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video is a script's takes for one network (owner, 09/11/2026), one video among them (`TakePart.video`, 17/12/2026), and a library from
/// before learns each take's network once.
@Suite("TakeVideoKey")
struct TakeVideoKeyTests {
    private let script = UUID()

    private func take(_ scriptID: UUID?, _ number: Int, _ platform: Platform?) -> Take {
        var take = TestData.take(scriptID: scriptID, number: number)
        take.platform = platform
        return take
    }

    @Test func aScriptsTakesForOneNetworkAreOneVideo() {
        let reels1 = take(script, 1, .reels), reels2 = take(script, 2, .reels), shorts = take(script, 3, .shorts)
        #expect(reels1.videoKey == reels2.videoKey)
        #expect(reels1.videoKey != shorts.videoKey)
        #expect(reels1.videoKey.takes(in: [reels1, shorts, reels2]).map(\.number) == [1, 2])
        #expect(TakeVideoKey.count(in: [reels1, reels2, shorts]) == 2)
    }

    @Test func aTakeWithoutAScriptIsAVideoOfItsOwn() {
        let first = take(nil, 1, .tiktok), second = take(nil, 2, .tiktok)
        #expect(first.videoKey != second.videoKey)
        #expect(first.videoKey.id == first.id.uuidString)
    }

    @Test func theIdNamesTheScriptAndTheNetwork() {
        #expect(take(script, 1, .reels).videoKey.id == "\(script.uuidString).reels")
        #expect(take(script, 1, nil).videoKey.id == script.uuidString)
    }

    @Test func theFirstCelebrationAndTheVoyageCountVideosTheSameWay() {
        let takes = [take(script, 1, .reels), take(script, 2, .shorts)]
        #expect(FirstCelebration.recordedVideos(in: takes) == 2)
        #expect(VoyageProgress.hasSingleTake(takes), "each network's video has one take")
        #expect(!VoyageProgress.hasSingleTake([take(script, 1, .reels), take(script, 2, .reels)]))
    }

    // MARK: - Videos of one script and network

    private func take(_ number: Int, _ platform: Platform, video: UUID?, minutes: Double) -> Take {
        var take = take(script, number, platform)
        take.recordedAt = TestData.now.addingTimeInterval(minutes * 60)
        take.part = video.map { TakePart(video: $0) }
        return take
    }

    /// A library from 1.0.2 (no take knows its video) opens with the same cards, ids, counts and stars as before.
    @Test func aLibraryFromBeforeOpensAsItWas() {
        let other = UUID()
        var starred = take(2, .reels, video: nil, minutes: 2)
        starred.isBest = true
        var freestyle = take(nil, 1, nil)
        freestyle.recordedAt = TestData.now.addingTimeInterval(6 * 60)
        var elsewhere = take(other, 1, .reels)
        elsewhere.recordedAt = TestData.now.addingTimeInterval(5 * 60)
        let takes = [
            take(1, .reels, video: nil, minutes: 1), starred, take(3, .reels, video: nil, minutes: 3), take(4, .shorts, video: nil, minutes: 4),
            elsewhere, freestyle,
        ]
        let videos = TakeLibraryFilter.videos(from: takes)
        #expect(videos.map(\.id) == [freestyle.id.uuidString, "\(other.uuidString).reels", "\(script.uuidString).shorts", "\(script.uuidString).reels"])
        #expect(videos.map(\.takes.count) == [1, 1, 1, 3])
        #expect(videos.map { $0.starred?.number } == [nil, nil, nil, 2])
        #expect(videos.map(\.takesLabel) == [nil, nil, nil, "3 takes · Best: Take 2"])
        #expect(TakeVideoKey.count(in: takes) == 4 && FirstCelebration.recordedVideos(in: takes) == 4)
    }

    /// The takes that go on with an old video join its card: the video's id is the one the old takes have without storing it.
    @Test func aTakeThatGoesOnWithAnOldVideoJoinsIt() {
        let old = [take(1, .reels, video: nil, minutes: 1), take(2, .reels, video: nil, minutes: 2)]
        let current = TakeVideoKey.current(ofScript: script, platform: .reels, in: old)
        #expect(current == old[0].videoKey && current.id == "\(script.uuidString).reels")
        let next = take(3, .reels, video: current.video, minutes: 3)
        #expect(next.videoKey == old[0].videoKey)
        #expect(TakeLibraryFilter.videos(from: old + [next]).map(\.takes.count) == [3])
        #expect(TakeVideoKey.current(ofScript: script, platform: .shorts, in: old) != current, "another network, another video")
    }

    @Test func theFirstVideoIsTheSameOnEveryLaunch() {
        #expect(TakeVideoKey.firstVideo(of: script, platform: .reels) == TakeVideoKey.firstVideo(of: script, platform: .reels))
        #expect(TakeVideoKey.firstVideo(of: script, platform: .reels) != TakeVideoKey.firstVideo(of: script, platform: .shorts))
        #expect(TakeVideoKey.firstVideo(of: script, platform: .reels) != script && TakeVideoKey.firstVideo(of: script, platform: nil) == script)
        let known = UUID(uuidString: "6F0C2B1E-4E77-4C1A-9C61-0B5A3F7E2D10") ?? UUID()
        #expect(TakeVideoKey.firstVideo(of: known, platform: .reels) == TakeVideoKey.firstVideo(of: known, platform: .reels))
    }

    /// "New video" of the same script and network is a card of its own, with its own star; the next takes join it.
    @MainActor
    @Test func aNewVideoIsACardOfItsOwn() {
        let fresh = UUID()
        let takes = [take(1, .reels, video: nil, minutes: 1), take(2, .reels, video: nil, minutes: 2), take(3, .reels, video: fresh, minutes: 3)]
        #expect(takes[2].videoKey != takes[0].videoKey && takes[2].videoKey.id == fresh.uuidString)
        #expect(TakeLibraryFilter.videos(from: takes).map(\.takes.count) == [1, 2])
        #expect(TakeVideoKey.count(in: takes) == 2)
        #expect(TakeVideoKey.current(ofScript: script, platform: .reels, in: takes).video == fresh)
        let service = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        service.load()
        service.setBest(takes[0].id, isBest: true)
        service.setBest(takes[2].id, isBest: true)
        #expect(service.takes.filter(\.isBest).count == 2, "a star in each video")
    }

    // MARK: - The one-time migration

    @Test func everyTakeOfAScriptGetsItsCurrentNetwork() {
        let gone = UUID()
        let takes = [take(script, 1, .tiktok), take(script, 2, nil), take(gone, 1, .reels), take(nil, 1, nil)]
        let result = TakePlatformMigration.migrated(takes) { $0 == script ? .shorts : nil }
        #expect(result.changed == 2)
        #expect(result.takes.map(\.platform) == [.shorts, .shorts, .reels, nil], "a gone script's take keeps its own; freestyle stays nil")
        #expect(result.takes.map(\.id) == takes.map(\.id))
        #expect(TakeVideoKey.count(in: result.takes) == 3, "the script's takes stay one video")
    }

    @Test func onlyTheNetworkChanges() {
        var starred = take(script, 1, .tiktok)
        starred.isBest = true
        starred.bestMarkedAt = TestData.now
        starred.isExported = true
        let migrated = TakePlatformMigration.migrated([starred]) { _ in .reels }.takes[0]
        var expected = starred
        expected.platform = .reels
        #expect(migrated == expected)
    }

    @MainActor
    @Test func theLibraryAdoptsTheNetworksAndSavesThem() {
        let repository = FakeTakeRepository(takes: [take(script, 1, .tiktok), take(script, 2, .tiktok)])
        let service = TakeLibraryService(repository: repository)
        service.load()
        #expect(service.adoptScriptNetworks { _ in .youtube } == 2)
        #expect(service.takes.allSatisfy { $0.platform == .youtube })
        #expect(repository.takes.allSatisfy { $0.platform == .youtube })
        #expect(service.adoptScriptNetworks { _ in .youtube } == 0, "nothing left to change")
    }
}
