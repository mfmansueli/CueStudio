//
//  ShareQueueService.swift
//  Cue Studio
//

import Foundation

/// The "Share to universe" queues that are not finished (8.1, 6.3), kept on this iPhone so that "Continue posting" is still there after the creator
/// leaves for a network's app, closes Cue or goes to another screen. A queue goes once every network is posted.
@MainActor
@Observable
final class ShareQueueService {
    private(set) var queues: [ShareQueue]

    private let defaults: UserDefaults
    private let now: () -> Date
    /// The creator changed a queue in this launch: from then on the queues in memory are the ones to keep.
    private var changed = false

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { .now }) {
        self.defaults = defaults
        self.now = now
        queues = Self.read(from: defaults)
    }

    /// Cue in front again: the queues are read once more until the creator changes one, since a launch while the iPhone was still locked
    /// read none, and its first change would have written over the stored ones.
    func reloadIfUnchanged() {
        guard !changed else { return }
        queues = Self.read(from: defaults)
    }

    private static func read(from defaults: UserDefaults) -> [ShareQueue] {
        defaults.data(forKey: DefaultsKey.shareQueues).flatMap { try? JSONDecoder().decode([ShareQueue].self, from: $0) } ?? []
    }

    // MARK: - Reading

    func queue(forTake takeID: UUID) -> ShareQueue? { queues.first { $0.takeID == takeID } }

    /// The queue the "Continue posting" card talks about: the oldest one that still has a network to post.
    var pending: ShareQueue? { queues.first(where: \.hasPending) }

    /// The review's Continue posting card: this video's own queue, when it has a network to post, even with an older video's queue paused
    /// before it (`pending`, the oldest, is the one Scripts and Takes talk about).
    func pending(forTake takeID: UUID) -> ShareQueue? { queue(forTake: takeID).flatMap { $0.hasPending ? $0 : nil } }

    /// The networks of this take left for later ("POST TO LINKEDIN LATER").
    func later(forTake takeID: UUID) -> [ShareQueueItem] { queue(forTake: takeID)?.later ?? [] }

    // MARK: - Changing

    /// A queue for a video, on its newest export. One left for it before goes on rather than starting over: the networks already posted
    /// stay posted (B9: "Edit first" on the second network, then Share, never offers the first one again), and the ones left for later and not
    /// picked again still wait. Nothing left to post, no queue.
    @discardableResult
    func begin(takeID: UUID, operationID: UUID, title: String, networks: [ShareDestination]) -> ShareQueue {
        var queue = ShareQueue(takeID: takeID, operationID: operationID, title: title, networks: networks, updatedAt: now())
        if let left = self.queue(forTake: takeID) {
            queue.keepPosted(from: left)
            queue.keepLater(from: left)
        }
        queues.removeAll { $0.takeID == takeID }
        if !queue.isDone { queues.append(queue) }
        save()
        return queue
    }

    func markPosted(takeID: UUID, network: ShareDestination) { change(takeID) { $0.markPosted(network) } }

    func handOff(takeID: UUID, network: ShareDestination?) { change(takeID) { $0.handOff(network) } }

    func postLater(takeID: UUID, network: ShareDestination) { change(takeID) { $0.postLater(network) } }

    func moveRestToLater(takeID: UUID) { change(takeID) { $0.moveRestToLater() } }

    func resume(takeID: UUID, network: ShareDestination) { change(takeID) { $0.resume(network) } }

    func discard(takeID: UUID) {
        queues.removeAll { $0.takeID == takeID }
        save()
    }

    /// "Delete my Cue data".
    func discardAll() {
        changed = true
        queues = []
        defaults.removeObject(forKey: DefaultsKey.shareQueues)
    }

    private func change(_ takeID: UUID, _ change: (inout ShareQueue) -> Void) {
        guard let index = queues.firstIndex(where: { $0.takeID == takeID }) else { return }
        change(&queues[index])
        queues[index].updatedAt = now()
        if queues[index].isDone { queues.remove(at: index) }
        save()
    }

    private func save() {
        changed = true
        defaults.set(try? JSONEncoder().encode(queues), forKey: DefaultsKey.shareQueues)
    }
}
