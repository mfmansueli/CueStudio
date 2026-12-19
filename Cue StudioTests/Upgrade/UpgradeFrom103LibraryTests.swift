//
//  UpgradeFrom103LibraryTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A creator's library saved by 1.0.3 opens whole in this build (scripts, takes with their edits, captions and Clean up, drafts with their
/// undo steps, the export ledger), nothing is set aside as unreadable, and saving it again keeps every value 1.0.3 wrote.
@MainActor
@Suite("Upgrade from 1.0.3: library")
struct UpgradeFrom103LibraryTests {
    private typealias Fixture = Upgrade103Fixture

    @Test func scriptsOpenWholeInEveryLanguage() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try LocalScriptRepository(directory: folder.appending(path: "Library")).load()
        #expect(library.scripts.count == Fixture.scriptCount)
        #expect(library.folders == ["Clientes", "Viagens"])
        #expect(Fixture.copies("scripts-kept-", in: folder.appending(path: "Library")).isEmpty)
        let languages = Set(library.scripts.compactMap(\.language))
        #expect(languages.isSuperset(of: [.portugueseBrazil, .english, .spanish, .arabic, .japanese, .hindi, .chineseTraditional, .korean]))
        #expect(languages.isSuperset(of: [.portuguesePortugal, .frenchCanada]), "regional variants keep their region")
        let rotina = try #require(library.scripts.first { $0.id == Fixture.id(101) })
        #expect(rotina.title == "Rotina da manhã" && rotina.folder == "Clientes" && rotina.platform == .tiktok && rotina.isFinished)
        #expect(try #require(library.scripts.first { $0.id == Fixture.id(108) }).text.hasPrefix("صباح الخير"))
    }

    @Test func takesOpenWholeWithTheirEdits() throws {
        let report = DecodingReport()
        let takes = try JSONDecoder.library.reporting(to: report).decode([Take].self, from: Fixture.data("takes"))
        #expect(report.notes.isEmpty, "\(report.notes)")
        #expect(takes.count == Fixture.takeCount)
        // Nothing 1.0.3 saved says what a take read or which video it is in: every one stands as it did.
        #expect(takes.allSatisfy { $0.reading == nil && $0.part == nil })
        let edited = try #require(takes.first { $0.id == Fixture.id(204) })
        let edit = try #require(edited.edit, "the edit is read")
        #expect(edited.isEdited && edited.isExported)
        #expect(edit.captions.map(\.text) == ["Receta rápida", "para hoy"])
        #expect(edit.captions.allSatisfy { $0.words.count == 2 })
        #expect(edit.captionTranscript?.words.count == 4 && edit.captionTranscript?.languageCode == "es")
        #expect(edit.sourceTranscripts.count == 1 && edit.sourceTranscripts.first?.sourceID == edit.sources.first?.id)
        #expect(edit.suggestions.map(\.status) == [.removed, .pending, .kept])
        #expect(edit.suggestions.allSatisfy { $0.cutWhenOpened == nil && $0.wordsAround == nil && $0.stop == nil })
        #expect(edit.captionsHeardIn == nil && edit.setAsideTranscripts.isEmpty && edit.partsSeen == nil)
        #expect(edit.timeline.segments.count == 2 && edit.texts.count == 1 && edit.music.count == 1 && edit.cover != nil)
        #expect(edit.captionLanguage == .spanish)
        let imported = try #require(takes.first { $0.id == Fixture.id(206) })
        #expect(imported.isImported && imported.platform == nil)
        let orphaned = try #require(takes.first { $0.id == Fixture.id(212) })
        #expect(orphaned.scriptReference?.title == "Roteiro apagado", "a take keeps the script it read after the script is gone")

        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let takesFolder = folder.appending(path: "Takes")
        #expect(try LocalTakeRepository(directory: takesFolder).loadTakes().map(\.id) == takes.map(\.id))
        #expect(Fixture.copies("takes-kept-", in: takesFolder).isEmpty, "nothing was set aside as unreadable")
    }

    /// Saved again by this build (any change, a star, a title repaired), the files keep every value 1.0.3 wrote.
    @Test func savingAgainKeepsEverything1_0_3Wrote() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let again = folder.appending(path: "Again", directoryHint: .isDirectory)

        let takes = LocalTakeRepository(directory: again)
        try takes.saveTakes(LocalTakeRepository(directory: folder.appending(path: "Takes")).loadTakes())
        let savedTakes = try JSONSerialization.jsonObject(with: Data(contentsOf: again.appending(path: "takes.json")))
        #expect(Fixture.lost(try Fixture.json("takes"), in: savedTakes).isEmpty, "\(Fixture.lost(try Fixture.json("takes"), in: savedTakes))")

        let scripts = LocalScriptRepository(directory: again)
        try scripts.save(LocalScriptRepository(directory: folder.appending(path: "Library")).load())
        let savedScripts = try JSONSerialization.jsonObject(with: Data(contentsOf: again.appending(path: "scripts.json")))
        #expect(Fixture.lost(try Fixture.json("scripts"), in: savedScripts).isEmpty)

        let drafts = QuickEditDraftStore(directory: folder.appending(path: "QuickEditDrafts"))
        let copies = QuickEditDraftStore(directory: again.appending(path: "Drafts"))
        for (name, take) in [("draft-edited", Fixture.id(204)), ("draft-new", Fixture.id(203))] {
            try copies.save(try #require(drafts.draft(for: take), "\(name) opens"))
            let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: again.appending(path: "Drafts/\(take.uuidString).json")))
            let lost = Fixture.lost(try Fixture.json(name), in: saved)
            #expect(lost.isEmpty, "\(name): \(lost)")
        }
    }

    @Test func draftsOpenWithTheirUndoSteps() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let drafts = QuickEditDraftStore(directory: folder.appending(path: "QuickEditDrafts"))
        #expect(drafts.hasDraft(for: Fixture.id(204)) && drafts.hasDraft(for: Fixture.id(203)))
        let edited = try #require(drafts.draft(for: Fixture.id(204)))
        #expect(edited.playhead == 3.5)
        #expect(edited.history.canUndo)
        // The draft is the take's saved edit trimmed to 15 s, as 1.0.3 left it.
        let takes = try JSONDecoder.library.decode([Take].self, from: Fixture.data("takes"))
        var trimmed = try #require(takes.first { $0.id == Fixture.id(204) }?.edit)
        trimmed.timeline.trimEnd(to: 15)
        #expect(edited.edit.timeline.editedDuration == trimmed.timeline.editedDuration)
        #expect(edited.edit.timeline.segments.map(\.id) == trimmed.timeline.segments.map(\.id))
        #expect(edited.edit.showsCaptions && edited.edit.captions == trimmed.captions)
        let fresh = try #require(drafts.draft(for: Fixture.id(203)))
        var short = TakeEdit(sourceDuration: 11, aspect: .portrait)
        short.timeline.trimEnd(to: 9)
        #expect(fresh.history.canUndo && fresh.edit.timeline.editedDuration == short.timeline.editedDuration)
        #expect(Fixture.copies(Fixture.id(204).uuidString + "-", in: folder.appending(path: "QuickEditDrafts/Kept")).isEmpty)
    }

    @Test func theExportLedgerKeepsItsCountedExport() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let operations = FileExportLedgerStore(url: folder.appending(path: "ExportLedger.json")).load()
        #expect(operations.count == 1)
        #expect(operations.first?.takeID == Fixture.id(204) && operations.first?.isCounted == true)
        #expect(operations.first?.deliveries == [.photoLibrary(assetID: "ABC/L0/001")])
        #expect(Fixture.copies("ExportLedger-kept-", in: folder).isEmpty)
    }

    /// Saved by 1.0.3 in the format each version keeps reading (`SavedEditReadingTests`).
    @Test func theSavedEditsFileOf1_0_3IsThere() throws {
        final class Token {}
        #expect(Bundle(for: Token.self).url(forResource: "saved-takes-1.0.3", withExtension: "json") != nil)
    }
}
