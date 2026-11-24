//
//  DroppedDocument.swift
//  Cue Studio
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A document dragged onto Cue (from Files, the Finder, another app beside it): text, Markdown, Fountain, rich text, HTML or a PDF, copied to
/// a folder of its own in the temporary directory under its own name (the system's copy goes once the drop ends, and the name becomes the
/// script's title). Whoever reads it throws it away after (`discard()`).
nonisolated struct DroppedDocument: Transferable, Sendable {
    let url: URL

    /// Where dropped documents wait to be read.
    static var folder: URL { URL.temporaryDirectory.appending(path: "DroppedDocuments", directoryHint: .isDirectory) }

    private static let fountain = UTType(filenameExtension: "fountain") ?? .plainText

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .pdf) { try copy($0.file, as: .pdf) }
        FileRepresentation(importedContentType: .rtf) { try copy($0.file, as: .rtf) }
        FileRepresentation(importedContentType: .html) { try copy($0.file, as: .html) }
        FileRepresentation(importedContentType: fountain) { try copy($0.file, as: fountain) }
        FileRepresentation(importedContentType: .plainText) { try copy($0.file, as: .plainText) }
    }

    /// `file` copied under `folder`, keeping its name; one with no extension (dragged text) gets the type's.
    static func copy(_ file: URL, as type: UTType) throws -> DroppedDocument {
        let own = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        var name = file.lastPathComponent
        if file.pathExtension.isEmpty, let ext = type.preferredFilenameExtension { name += ".\(ext)" }
        let destination = own.appending(path: name)
        do {
            try FileManager.default.copyItem(at: file, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: own)
            throw error
        }
        return DroppedDocument(url: destination)
    }

    /// The copy and its folder go.
    func discard() {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
