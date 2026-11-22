//
//  FakeExportLedgerStore.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// The ledger's disk, kept in memory: a second `ExportLedgerService` on the same store is the app after a restart.
@MainActor
final class FakeExportLedgerStore: ExportLedgerStoring {
    var operations: [ExportOperation]
    private(set) var saves = 0

    init(operations: [ExportOperation] = []) {
        self.operations = operations
    }

    /// What a launch while the iPhone was locked couldn't read: `load` gives nothing, `reloadIfUnread` gives this once.
    var unread: [ExportOperation]?

    func load() -> [ExportOperation] { unread == nil ? operations : [] }

    var isUnread: Bool { unread != nil }

    func reloadIfUnread() -> [ExportOperation]? {
        defer { unread = nil }
        return unread
    }

    func save(_ operations: [ExportOperation]) {
        self.operations = operations
        saves += 1
    }
}
