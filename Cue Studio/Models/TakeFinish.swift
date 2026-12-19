//
//  TakeFinish.swift
//  Cue Studio
//

import Foundation

/// How a finished video went out (6.2, Finished): **shared**, or only **saved** (kept in Photos or Files, or sent by AirDrop), with the
/// networks the creator confirmed and the day it last left Cue. Never set by hand: read from the posts confirmed (`ShareRecord`) and the
/// proof kept of each export (`ExportLedgerService`). Saved is only said when the proof says so: whatever can't be proved stays shared.
nonisolated struct TakeFinish: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case shared, saved
    }

    let kind: Kind
    /// Where the creator said it is live, in the order they confirmed. Never a guess: empty when it was handed to a network with no word after.
    let networks: [Platform]
    /// The last day it is known to have left Cue; nil for a video that went out before Cue kept it.
    let date: Date?

    /// "Saved", the tag of a video only saved, wherever a tag would say "Shared".
    static var savedLabel: String {
        String(
            localized: "takes.saved", defaultValue: "Saved",
            comment: "Tag on a video that was saved to Photos or Files and not shared yet, where another video's tag says Shared. It describes the video and agrees with the word for video; not the confirmation that something was just saved."
        )
    }

    /// Nil when none of the video's takes went out.
    /// - Parameter takes: every take of the video: any of them may hold the export or the confirmed post.
    init?(takes: [Take], facts: TakeFinishFacts) {
        let records = takes.compactMap { facts.record(of: $0.id) }
        let exported = takes.filter(\.isExported)
        guard !records.isEmpty || !exported.isEmpty else { return nil }
        let operations = takes.flatMap { facts.operations(of: $0.id) }
        var networks: [Platform] = []
        for platform in records.flatMap(\.platforms) where !networks.contains(platform) { networks.append(platform) }
        self.networks = networks
        date = (operations.compactMap(\.lastKnownDelivery) + records.compactMap(\.date)).max()
        let isSaved = records.isEmpty && facts.isLedgerRead && exported.allSatisfy { Self.isOnlySaved(facts.operations(of: $0.id)) }
        kind = isSaved ? .saved : .shared
    }

    /// An exported take's operations prove it was only saved: a delivery is known, and every one stayed with the creator. An operation that
    /// dropped its oldest deliveries (`ExportOperation.maxDeliveriesKept`) may have lost the one that didn't, and proves nothing.
    private static func isOnlySaved(_ operations: [ExportOperation]) -> Bool {
        let delivered = operations.filter { $0.isCounted && !$0.deliveries.isEmpty }
        return !delivered.isEmpty && delivered.allSatisfy { operation in
            operation.deliveries.count < ExportOperation.maxDeliveriesKept && operation.deliveries.allSatisfy(\.staysWithTheCreator)
        }
    }
}
