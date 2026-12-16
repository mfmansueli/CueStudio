//
//  ShareQueue.swift
//  Cue Studio
//

import Foundation

/// The networks one video goes to, one after the other (8.1 "Share to universe"): Cue opens the share sheet for each, the creator posts there and
/// comes back, and Cue asks "Posted on {network}?". Only a yes makes a network **posted**. Pure value logic; `ShareQueueService` keeps it.
nonisolated struct ShareQueue: Codable, Hashable, Identifiable, Sendable {
    let takeID: UUID
    /// The exported file all the networks share: one export, one count.
    var operationID: UUID
    /// The script's title, for "Next: TikTok · 3 habits that fixed my mornings".
    let title: String
    var items: [ShareQueueItem]
    /// When the creator last moved it (began it, posted, left a network for later). Nil in queues saved before notifications: they count
    /// from when the notifications started (`NotificationState.startedAt`).
    var updatedAt: Date?
    /// The network whose app took the video, until the creator answers "Posted on {network}?": kept so that the question, not Send again,
    /// comes back when iOS ended Cue meanwhile. Nil in queues saved before it.
    var handedOff: ShareDestination?

    var id: UUID { takeID }

    init(takeID: UUID, operationID: UUID, title: String, networks: [ShareDestination], updatedAt: Date? = nil) {
        self.takeID = takeID
        self.operationID = operationID
        self.title = title
        items = networks.map { ShareQueueItem(network: $0, state: .pending) }
        self.updatedAt = updatedAt
    }

    // MARK: - Reading

    /// The network being posted now: the first one still pending.
    var current: ShareQueueItem? { items.first { $0.state == .pending } }

    /// The one after it, for "We'll open Reels next."
    var next: ShareQueueItem? { items.filter { $0.state == .pending }.dropFirst().first }

    var hasPending: Bool { current != nil }

    var count: Int { items.count }

    /// "1 OF 3": the position of `item` in the queue, from 1.
    func position(of item: ShareQueueItem) -> Int { (items.firstIndex { $0.network == item.network } ?? 0) + 1 }

    var posted: [ShareDestination] { items.filter { $0.state == .posted }.map(\.network) }

    var later: [ShareQueueItem] { items.filter { $0.state == .later } }

    /// Nothing is waiting any more, and nothing is left for later: the queue can go.
    var isDone: Bool { items.allSatisfy { $0.state == .posted } }

    // MARK: - Changing

    mutating func markPosted(_ network: ShareDestination) { set(network, to: .posted) }

    /// The video went to `network`'s app (or, nil, the question was answered or put aside).
    mutating func handOff(_ network: ShareDestination?) { handedOff = network }

    mutating func postLater(_ network: ShareDestination) { set(network, to: .later) }

    /// ✕ on the Continue posting card: everything still pending is left for later.
    mutating func moveRestToLater() {
        for index in items.indices where items[index].state == .pending { items[index].state = .later }
        handedOff = nil
    }

    /// The networks `left` (this video's earlier queue) already posted are posted here too.
    mutating func keepPosted(from left: ShareQueue) {
        for index in items.indices where left.posted.contains(items[index].network) { items[index].state = .posted }
    }

    /// The networks `left` was keeping for later, and not picked again, keep waiting here, after the picked ones: sharing again never drops them
    /// (nor their reminders, which need the network still waiting).
    mutating func keepLater(from left: ShareQueue) {
        items += left.later.filter { waiting in !items.contains { $0.network == waiting.network } }
    }

    /// "POST TO LINKEDIN LATER", or its reminder: that network is the one being posted now, ahead of any other still pending (a paused queue
    /// keeps its networks pending), so the step and the queue agree on which one it is.
    mutating func resume(_ network: ShareDestination) {
        guard let index = items.firstIndex(where: { $0.network == network }) else { return }
        var item = items.remove(at: index)
        item.state = .pending
        items.insert(item, at: items.firstIndex { $0.state == .pending } ?? items.endIndex)
    }

    private mutating func set(_ network: ShareDestination, to state: ShareQueueItem.State) {
        guard let index = items.firstIndex(where: { $0.network == network }) else { return }
        items[index].state = state
        if handedOff == network { handedOff = nil }
    }
}
