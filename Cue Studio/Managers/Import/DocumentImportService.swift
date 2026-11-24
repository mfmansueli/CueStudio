//
//  DocumentImportService.swift
//  Cue Studio
//

import PDFKit
import UIKit
import UniformTypeIdentifiers

/// Reads .txt, .md, .rtf, .html, .pdf and .fountain files. Google Docs and Notion reach Cue through
/// the Files app (exported documents) or the clipboard.
@MainActor
@Observable
final class DocumentImportService: DocumentImporting {
    let supportedTypes: [UTType] = [
        .plainText, .utf8PlainText, .rtf, .rtfd, .html, .pdf,
        UTType(filenameExtension: "md") ?? .plainText,
        UTType(filenameExtension: "fountain") ?? .plainText,
    ]

    /// A document opened from Files or another app, or dropped on Scripts, until the import sheet reads it (`takeWaitingDocument()`).
    private(set) var waitingDocument: WaitingDocument?

    /// `document` waits for the import sheet; one that was still waiting goes.
    func hold(_ document: WaitingDocument) {
        waitingDocument?.discard()
        waitingDocument = document
    }

    /// The waiting document, taken once.
    func takeWaitingDocument() -> WaitingDocument? {
        defer { waitingDocument = nil }
        return waitingDocument
    }

    /// Read off the main thread (a long PDF's text layer takes seconds), except HTML: WebKit reads it, on the main thread only.
    func importDocument(at url: URL) async throws -> ImportedDocument {
        let ext = url.pathExtension.lowercased()
        if ext == "html" || ext == "htm" { return try Self.read(url) }
        return try await Task.detached(priority: .userInitiated) { try Self.read(url) }.value
    }

    nonisolated private static func read(_ url: URL) throws -> ImportedDocument {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let ext = url.pathExtension.lowercased()
        let raw: String
        switch ext {
        case "pdf":
            guard let document = PDFDocument(url: url) else { throw DocumentImportError.unreadable }
            raw = ScriptTextNormalizer.normalize(document.string ?? "", joinWrappedLines: true)
        case "rtf", "rtfd":
            raw = ScriptTextNormalizer.normalize(try attributedText(at: url, type: .rtf))
        case "html", "htm":
            raw = ScriptTextNormalizer.normalize(try attributedText(at: url, type: .html))
        case "fountain":
            raw = ScriptTextNormalizer.normalizeFountain(try plainText(at: url))
        default:
            raw = ScriptTextNormalizer.normalize(try plainText(at: url))
        }
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DocumentImportError.noText }
        return ImportedDocument(
            title: ScriptTextNormalizer.suggestedTitle(fileName: url.lastPathComponent, text: raw),
            text: raw,
            kind: ext.isEmpty ? "TXT" : ext.uppercased()
        )
    }

    /// Pages of a scanned PDF as images, for text recognition when the file has no text layer. At most `maxPages` (each is a
    /// 2000 px picture in memory), drawn off the main thread so the sheet never freezes; the file's page count comes with them,
    /// so the sheet can say when not every page was read.
    func pageImages(ofPDFAt url: URL, maxPages: Int = 10) async -> ScannedPDFPages {
        await Task.detached(priority: .userInitiated) { Self.drawPages(ofPDFAt: url, maxPages: maxPages) }.value
    }

    nonisolated private static func drawPages(ofPDFAt url: URL, maxPages: Int) -> ScannedPDFPages {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url) else { return ScannedPDFPages(images: [], pageCount: 0) }
        let images: [CGImage] = (0..<min(document.pageCount, maxPages)).compactMap { index in
            guard let page = document.page(at: index) else { return nil }
            let bounds = page.bounds(for: .mediaBox)
            let scale = 2000 / max(bounds.width, bounds.height, 1)
            return page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox).cgImage
        }
        return ScannedPDFPages(images: images, pageCount: document.pageCount)
    }

    func clipboardText() -> String? {
        guard UIPasteboard.general.hasStrings, let string = UIPasteboard.general.string else { return nil }
        let text = ScriptTextNormalizer.normalize(string)
        return text.isEmpty ? nil : text
    }

    // MARK: - Readers

    nonisolated private static func plainText(at url: URL) throws -> String {
        var encoding = String.Encoding.utf8
        if let text = try? String(contentsOf: url, usedEncoding: &encoding) { return text }
        if let text = try? String(contentsOf: url, encoding: .isoLatin1) { return text }
        throw DocumentImportError.unreadable
    }

    nonisolated private static func attributedText(at url: URL, type: NSAttributedString.DocumentType) throws -> String {
        do {
            return try NSAttributedString(url: url, options: [.documentType: type], documentAttributes: nil).string
        } catch {
            throw DocumentImportError.unreadable
        }
    }
}
