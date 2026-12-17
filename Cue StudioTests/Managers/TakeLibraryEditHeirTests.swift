//
//  TakeLibraryEditHeirTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Deleting the take that holds a video in parts' edit (the review's trash) hands the edit, and the draft open on it, to another of its takes;
/// Undo puts both back. A video of whole takes loses the edit with its take, as before.
@MainActor
@Suite("TakeLibraryService edit heir")
struct TakeLibraryEditHeirTests {
    private let script = ContinuationData.script()

    private func take(_ number: Int, from start: String? = nil, until stop: String?) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop)
    }

    /// Three parts; the first holds an edit playing all three (the second and third as its other recordings), and a draft of it.
    private func video(drafts: FakeDraftStore) throws -> (takes: [Take], service: TakeLibraryService) {
        var first = take(1, until: "Segunda parte")
        let second = take(2, from: "Segunda parte", until: "Terceira parte")
        let third = take(3, from: "Terceira parte", until: nil)
        var edit = TakeEdit(sourceDuration: first.duration, aspect: first.aspect)
        let sources = [second, third].map { ClipSource(fileName: "\(UUID().uuidString).mov", duration: $0.duration, title: "", takeID: $0.id) }
        for source in sources { edit.timeline.insertClip(source: source.id, duration: source.duration) }
        edit.sources = sources
        first.edit = edit
        first.isEdited = true
        drafts.drafts[first.id] = QuickEditDraft(takeID: first.id, edit: edit, playhead: 3, history: EditHistory(), savedAt: TestData.now)
        try Data([0]).write(to: URL.temporaryDirectory.appending(path: first.fileName))
        let service = TakeLibraryService(repository: FakeTakeRepository(takes: [first, second, third]), drafts: drafts)
        service.load()
        return ([first, second, third], service)
    }

    /// The first test of every stage: whole takes lose the edit with the take that held it, as in 1.0.2.
    @Test func wholeTakesLoseTheEditWithItsTake() throws {
        var edited = take(2, until: nil)
        edited.edit = TakeEdit(sourceDuration: edited.duration, aspect: edited.aspect)
        let other = take(1, until: nil)
        let service = TakeLibraryService(repository: FakeTakeRepository(takes: [other, edited]))
        service.load()
        let removed = try #require(service.remove(edited.id, keepingEditFor: script))
        #expect(removed.heir == nil && removed.formerTakeFile == nil)
        #expect(service.take(id: other.id) == other)
    }

    @Test func theEditGoesOnToATakeItAlreadyPlays() throws {
        let drafts = FakeDraftStore()
        let (takes, service) = try video(drafts: drafts)
        defer { try? FileManager.default.removeItem(at: URL.temporaryDirectory.appending(path: takes[0].fileName)) }
        let removed = try #require(service.remove(takes[0].id, keepingEditFor: script))
        let file = try #require(removed.formerTakeFile)
        defer { EditMediaFiles.remove([file]) }
        #expect(removed.heir == takes[1])
        let heir = try #require(service.take(id: takes[1].id))
        let edit = try #require(heir.edit)
        #expect(heir.isEdited)
        let former = try #require(edit.sources.first { $0.takeID == takes[0].id })
        #expect(former.fileName == file && EditMediaFiles.exists(file))
        #expect(edit.timeline.segments.map(\.sourceID) == [former.id, nil, edit.sources.first { $0.takeID == takes[2].id }?.id])
        let draft = try #require(drafts.drafts[takes[1].id])
        #expect(draft.playhead == 3 && draft.edit.sources.contains { $0.takeID == takes[0].id })

        service.purge(removed)
        #expect(EditMediaFiles.exists(file), "the moved edit still plays the deleted take's recording")
        #expect(drafts.drafts[takes[0].id] == nil && drafts.drafts[takes[1].id] != nil)
        #expect(service.take(id: takes[1].id)?.edit == edit)
    }

    @Test func undoPutsBothTakesBack() throws {
        let drafts = FakeDraftStore()
        let (takes, service) = try video(drafts: drafts)
        defer { try? FileManager.default.removeItem(at: URL.temporaryDirectory.appending(path: takes[0].fileName)) }
        let before = service.takes
        let removed = try #require(service.remove(takes[0].id, keepingEditFor: script))
        let file = try #require(removed.formerTakeFile)
        service.restore(removed)
        #expect(service.takes == before)
        #expect(drafts.drafts[takes[1].id] == nil && drafts.drafts[takes[0].id] != nil)
        #expect(!EditMediaFiles.exists(file))
    }

    /// A take with an edit of its own is never written over: the edit goes to one without.
    @Test func aTakeWithItsOwnEditKeepsIt() throws {
        let drafts = FakeDraftStore()
        let (takes, service) = try video(drafts: drafts)
        defer { try? FileManager.default.removeItem(at: URL.temporaryDirectory.appending(path: takes[0].fileName)) }
        drafts.drafts[takes[1].id] = QuickEditDraft(
            takeID: takes[1].id, edit: TakeEdit(sourceDuration: 1, aspect: .portrait), playhead: 0, history: EditHistory(), savedAt: TestData.now
        )
        let removed = try #require(service.remove(takes[0].id, keepingEditFor: script))
        defer { removed.formerTakeFile.map { EditMediaFiles.remove([$0]) } }
        #expect(removed.heir?.id == takes[2].id)
        #expect(service.take(id: takes[2].id)?.edit?.timeline.segments.map(\.sourceID).contains(nil) == true)
        #expect(drafts.drafts[takes[1].id]?.edit.sourceDuration == 1)
    }
}
