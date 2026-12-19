//
//  TakeFinishService.swift
//  Cue Studio
//

import Foundation

/// How each finished video went out (`TakeFinish`), for every screen that says it: Takes, the review, Scripts. It reads the exports and the
/// confirmed posts, and groups them again only when one of them changes: a screen may ask for every row of every frame.
@MainActor
@Observable
final class TakeFinishService {
    private struct Kept {
        let operations: [ExportOperation]
        let records: [ShareRecord]
        let facts: TakeFinishFacts
        let revision: Int
    }

    private let ledger: ExportLedgerService
    private let milestones: MilestoneService
    @ObservationIgnored private var kept: Kept?

    init(ledger: ExportLedgerService, milestones: MilestoneService) {
        self.ledger = ledger
        self.milestones = milestones
    }

    /// Changes whenever an export or a confirmed post does: what a screen that keeps its work compares.
    var revision: Int { current.revision }

    /// Nil when none of the video's takes went out.
    func finish(of takes: [Take]) -> TakeFinish? {
        TakeFinish(takes: takes, facts: current.facts)
    }

    /// The same arrays as last time compare at once (they share their storage), so this costs nothing while nothing changes.
    private var current: Kept {
        let (operations, records, isRead) = (ledger.operations, milestones.records, ledger.isRead)
        if let kept, kept.facts.isLedgerRead == isRead, kept.operations == operations, kept.records == records { return kept }
        let facts = TakeFinishFacts(operations: operations, records: records, isLedgerRead: isRead)
        let fresh = Kept(operations: operations, records: records, facts: facts, revision: (kept?.revision ?? 0) + 1)
        kept = fresh
        return fresh
    }
}
