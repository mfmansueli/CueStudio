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
    /// The file is there but `load` couldn't read it: what it names isn't known.
    var isUnread: Bool { get }
}

extension ExportLedgerStoring {
    func reloadIfUnread() -> [ExportOperation]? { nil }
    var isUnread: Bool { false }
}
