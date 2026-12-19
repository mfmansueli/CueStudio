//
//  ExportOperation.swift
//  Cue Studio
//

import Foundation

/// One exported file and what happened to it. Saving it and then sharing it are two deliveries of the same operation,
/// and a free export is counted once per operation (`ExportLedgerService`).
nonisolated struct ExportOperation: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let takeID: UUID
    /// What the file was made from (`ExportFingerprint`): the same edit and settings give the same value.
    let fingerprint: String
    /// The exported file's name in the temporary folder (the folder's path changes between launches, the name does not).
    var fileName: String
    let createdAt: Date
    /// The video's identifier in the photo library once it was saved there (Share Kit asks for it).
    var photosAssetID: String?
    /// Set the first time a delivery counted; nil until then.
    var countedAt: Date?
    /// Every delivery seen, in order (a repeated callback is not added twice).
    var deliveries: [DeliveryEvidence] = []

    /// The oldest delivery goes past this many.
    static let maxDeliveriesKept = 8

    var isCounted: Bool { countedAt != nil }

    /// The last moment this file is known to have left Cue: when it first counted, or, for one that carries an earlier count (the same video
    /// made again, a queue's) and was delivered itself, no earlier than when it was made. Nil for one that never left.
    var lastKnownDelivery: Date? {
        guard let countedAt else { return nil }
        return deliveries.isEmpty ? countedAt : max(countedAt, createdAt)
    }
}
