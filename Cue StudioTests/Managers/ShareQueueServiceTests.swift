//
//  ShareQueueServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The queues that are not finished: kept across launches, one per video, gone once every network is posted.
@MainActor
@Suite("ShareQueueService")
struct ShareQueueServiceTests {
    private func make() -> (ShareQueueService, TestDefaults) {
        let defaults = TestDefaults()
        return (ShareQueueService(defaults: defaults.defaults), defaults)
    }

    @Test func aQueueSurvivesARelaunch() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "3 habits", networks: [.tiktok, .reels])
        service.markPosted(takeID: take, network: .tiktok)
        let again = ShareQueueService(defaults: defaults.defaults)
        #expect(again.queue(forTake: take)?.posted == [.tiktok])
        #expect(again.pending?.current?.network == .reels)
    }

    /// A launch while the iPhone was still locked read no queues (the stored ones written meanwhile by the last launch): Cue in front reads
    /// them again, and once the creator changes a queue, what is in memory is what stays.
    @Test func queuesUnreadAtLaunchAreReadOnceCueIsInFront() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let locked = ShareQueueService(defaults: defaults.defaults)
        let take = UUID()
        ShareQueueService(defaults: defaults.defaults).begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .reels])
        #expect(locked.queues.isEmpty)
        locked.reloadIfUnchanged()
        #expect(locked.queue(forTake: take) != nil)
        locked.markPosted(takeID: take, network: .tiktok)
        defaults.defaults.removeObject(forKey: DefaultsKey.shareQueues)
        locked.reloadIfUnchanged()
        #expect(locked.queue(forTake: take)?.posted == [.tiktok], "a queue the creator changed is never read over")
    }

    @Test func aQueueRemembersWhenItLastMovedForTheNotifications() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        var now = TestData.now
        let service = ShareQueueService(defaults: defaults.defaults, now: { now })
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .reels])
        #expect(service.queue(forTake: take)?.updatedAt == TestData.now)
        now += 3600
        service.postLater(takeID: take, network: .tiktok)
        #expect(service.queue(forTake: take)?.updatedAt == TestData.now + 3600)
    }

    @Test func aQueueSavedBeforeTheTimestampStillOpens() throws {
        // A queue without `updatedAt` is what builds before the notifications saved.
        let old = try JSONEncoder().encode([ShareQueue(takeID: UUID(), operationID: UUID(), title: "A", networks: [.tiktok])])
        #expect(!(String(bytes: old, encoding: .utf8) ?? "").contains("updatedAt"))
        let queues = try JSONDecoder().decode([ShareQueue].self, from: old)
        #expect(queues.first?.updatedAt == nil && queues.first?.current?.network == .tiktok)
    }

    @Test func aNewQueueForTheSameVideoReplacesTheOldOne() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok])
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.linkedin, .shorts])
        #expect(service.queues.count == 1 && service.queue(forTake: take)?.count == 2)
    }

    /// B9: "Edit first" on the second network, then Share again with the same networks: the queue goes on with the new export, and the
    /// network already posted isn't offered again (nor is a queue kept when nothing is left to post).
    @Test func aQueueStartedAgainKeepsWhatWasPostedOnTheNewExport() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .reels])
        service.markPosted(takeID: take, network: .tiktok)
        let edited = UUID()
        service.begin(takeID: take, operationID: edited, title: "A", networks: [.tiktok, .reels])
        let queue = service.queue(forTake: take)
        #expect(queue?.operationID == edited)
        #expect(queue?.posted == [.tiktok])
        #expect(queue?.current?.network == .reels)
        #expect(queue?.position(of: ShareQueueItem(network: .reels, state: .pending)) == 2, "still 2 OF 2")

        let other = UUID()
        service.begin(takeID: other, operationID: UUID(), title: "B", networks: [.tiktok, .reels])
        service.markPosted(takeID: other, network: .tiktok)
        service.begin(takeID: other, operationID: UUID(), title: "B", networks: [.tiktok])
        #expect(service.queue(forTake: other) == nil, "nothing left to post")
    }

    /// Sharing a video again with networks it is already live on never drops the ones left for later, nor their reminders.
    @Test func beginAgainKeepsTheNetworksLeftForLater() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .reels, .shorts])
        service.markPosted(takeID: take, network: .tiktok)
        service.postLater(takeID: take, network: .reels)
        service.postLater(takeID: take, network: .shorts)
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok])
        #expect(service.queue(forTake: take)?.posted == [.tiktok])
        #expect(service.later(forTake: take).map(\.network) == [.reels, .shorts])

        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .shorts])
        let queue = service.queue(forTake: take)
        #expect(queue?.current?.network == .shorts, "picked again: its turn now")
        #expect(service.later(forTake: take).map(\.network) == [.reels], "not picked: still waits")
    }

    @Test func aQueueGoesWhenEveryNetworkIsPosted() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .reels])
        service.markPosted(takeID: take, network: .tiktok)
        service.markPosted(takeID: take, network: .reels)
        #expect(service.queue(forTake: take) == nil && service.pending == nil)
    }

    @Test func aQueueWithNetworksLeftForLaterStaysButHasNothingPending() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let take = UUID()
        service.begin(takeID: take, operationID: UUID(), title: "A", networks: [.tiktok, .linkedin])
        service.markPosted(takeID: take, network: .tiktok)
        service.moveRestToLater(takeID: take)
        #expect(service.pending == nil, "no card: nothing is waiting its turn")
        #expect(service.later(forTake: take).map(\.network) == [.linkedin], "but POST TO LINKEDIN LATER is there")
    }

    /// The review's card is its own video's, even with an older video's queue paused before it.
    @Test func theReviewsCardIsItsOwnVideosQueue() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let older = UUID()
        let this = UUID()
        service.begin(takeID: older, operationID: UUID(), title: "Older", networks: [.tiktok])
        service.begin(takeID: this, operationID: UUID(), title: "This", networks: [.reels])
        #expect(service.pending(forTake: this)?.takeID == this)
        service.moveRestToLater(takeID: this)
        #expect(service.pending(forTake: this) == nil, "nothing waiting its turn: no card")
    }

    @Test func theCardTalksAboutTheOldestQueueWithATurn() {
        let (service, defaults) = make()
        defer { defaults.tearDown() }
        let first = UUID()
        let second = UUID()
        service.begin(takeID: first, operationID: UUID(), title: "First", networks: [.tiktok])
        service.begin(takeID: second, operationID: UUID(), title: "Second", networks: [.reels])
        #expect(service.pending?.takeID == first)
        service.moveRestToLater(takeID: first)
        #expect(service.pending?.takeID == second)
    }
}
