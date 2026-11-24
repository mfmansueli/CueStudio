//
//  WaitingDocument.swift
//  Cue Studio
//

import Foundation

/// A document handed to Cue from outside, waiting for the import sheet to read it: opened from Files or another app ("Open in", "Copy to Cue
/// Studio") or dropped on Scripts. `ownCopy`: Cue's own copy (the one iOS leaves in Documents/Inbox, or the drop's folder), gone once read.
nonisolated struct WaitingDocument: Equatable, Sendable {
    let id = UUID()
    let url: URL
    let ownCopy: URL?

    /// A file opened from Files or another app: the copy iOS made in Documents/Inbox is Cue's own.
    static func opened(_ url: URL) -> WaitingDocument {
        let inInbox = url.deletingLastPathComponent().lastPathComponent == "Inbox"
        return WaitingDocument(url: url, ownCopy: inInbox ? url : nil)
    }

    /// A document dropped on Scripts, in its own folder.
    static func dropped(_ document: DroppedDocument) -> WaitingDocument {
        WaitingDocument(url: document.url, ownCopy: document.url.deletingLastPathComponent())
    }

    /// Cue's copy goes (nothing when the file is the creator's own).
    func discard() {
        guard let ownCopy else { return }
        try? FileManager.default.removeItem(at: ownCopy)
    }
}
