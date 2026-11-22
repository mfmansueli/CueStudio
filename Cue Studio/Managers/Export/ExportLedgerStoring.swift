//
//  ExportLedgerStoring.swift
//  Cue Studio
//

import Foundation

/// Where the export operations are kept between launches, so an interruption or a restored app never counts the same
/// export twice.
protocol ExportLedgerStoring: AnyObject {
    func load() -> [ExportOperation]
    func save(_ operations: [ExportOperation])
    /// What `load` couldn't read (the iPhone not unlocked since it started), read now; nil when there is nothing to read again.
    func reloadIfUnread() -> [ExportOperation]?
}

extension ExportLedgerStoring {
    func reloadIfUnread() -> [ExportOperation]? { nil }
}
