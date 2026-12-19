//
//  TakeFinishFacts.swift
//  Cue Studio
//

import Foundation

/// What Cue knows of the videos that went out, by take, for `TakeFinish`: the exports (`ExportLedgerService.operations`) and the posts confirmed
/// (`MilestoneService.records`). Grouped once, so a library of hundreds of videos asks without searching the lists each time.
nonisolated struct TakeFinishFacts: Sendable {
    /// False while the ledger is there and couldn't be read: a share in it isn't known, so nothing is said to be only saved.
    let isLedgerRead: Bool
    private let operationsByTake: [UUID: [ExportOperation]]
    private let recordByTake: [UUID: ShareRecord]

    init(operations: [ExportOperation], records: [ShareRecord], isLedgerRead: Bool = true) {
        self.isLedgerRead = isLedgerRead
        operationsByTake = Dictionary(grouping: operations, by: \.takeID)
        recordByTake = Dictionary(records.map { ($0.takeID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func operations(of takeID: UUID) -> [ExportOperation] { operationsByTake[takeID] ?? [] }

    func record(of takeID: UUID) -> ShareRecord? { recordByTake[takeID] }
}
