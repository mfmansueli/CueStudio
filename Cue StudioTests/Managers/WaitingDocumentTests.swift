//
//  WaitingDocumentTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Cue_Studio

/// A document handed to Cue from outside (opened from Files, dropped on Scripts) waits for Import; Cue's own copy goes once read, the
/// creator's own file never.
@MainActor
struct WaitingDocumentTests {
    private func file(named name: String, in folder: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data("Hello, this is my script.".utf8).write(to: url)
        return url
    }

    @Test func theInboxCopyGoesAndTheCreatorsFileStays() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let inbox = try file(named: "Script.txt", in: root.appending(path: "Inbox"))
        let own = try file(named: "Script.txt", in: root.appending(path: "Mine"))

        WaitingDocument.opened(inbox).discard()
        WaitingDocument.opened(own).discard()
        #expect(!FileManager.default.fileExists(atPath: inbox.path))
        #expect(FileManager.default.fileExists(atPath: own.path))
    }

    @Test func aDroppedDocumentKeepsItsNameAndItsFolderGoes() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try file(named: "My video idea.md", in: root)
        let dropped = try DroppedDocument.copy(source, as: .plainText)
        #expect(dropped.url.lastPathComponent == "My video idea.md")
        #expect(FileManager.default.fileExists(atPath: source.path), "the original stays where it was")

        WaitingDocument.dropped(dropped).discard()
        #expect(!FileManager.default.fileExists(atPath: dropped.url.deletingLastPathComponent().path))
    }

    @Test func draggedTextWithNoExtensionGetsTheTypes() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let dropped = try DroppedDocument.copy(try file(named: "Notes", in: root), as: .plainText)
        defer { dropped.discard() }
        #expect(dropped.url.lastPathComponent == "Notes.txt")
    }

    @Test func theImportSheetTakesTheWaitingDocumentOnceAndANewOneReplacesTheOld() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let importer = DocumentImportService()
        let older = try file(named: "Older.txt", in: root.appending(path: "Inbox"))
        let newer = try file(named: "Newer.txt", in: root.appending(path: "Inbox"))
        importer.hold(.opened(older))
        importer.hold(.opened(newer))
        #expect(!FileManager.default.fileExists(atPath: older.path), "the one still waiting goes")

        let taken = try #require(importer.takeWaitingDocument())
        #expect(taken.url == newer)
        #expect(importer.takeWaitingDocument() == nil)
        let document = try await importer.importDocument(at: taken.url)
        #expect(document.text.contains("my script"))
        taken.discard()
        #expect(!FileManager.default.fileExists(atPath: newer.path))
    }
}
