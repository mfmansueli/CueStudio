//
//  TakeEditPartsSeenTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The takes of a video in parts the editor has offered: kept with the edit, outside its undo steps and outside the video.
@MainActor
@Suite("TakeEdit: parts seen")
struct TakeEditPartsSeenTests {
    private func montage() -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.insertClips([ClipInsertion(source: ClipSource(fileName: "part.mov", duration: 10, title: "Part"))])
        return edit
    }

    @Test func itIsKeptWithTheEditAndAnEditFromBeforeHasNone() throws {
        var edit = montage()
        let seen = [UUID(), UUID()]
        edit.partsSeen = seen
        let decoded = try JSONDecoder().decode(TakeEdit.self, from: JSONEncoder().encode(edit))
        #expect(decoded.partsSeen == seen)
        #expect(decoded == edit)
        let before = try JSONDecoder().decode(TakeEdit.self, from: JSONEncoder().encode(montage()))
        #expect(before.partsSeen == nil)
    }

    /// Offering a take changes nothing in the file: the same video, never another export.
    @Test func itIsNotPartOfTheVideo() {
        for edit in [montage(), TakeEdit(sourceDuration: 20, aspect: .portrait)] {
            var seen = edit
            seen.partsSeen = [UUID()]
            let take = UUID()
            let source = URL(fileURLWithPath: "/nonexistent/take.mov")
            #expect(
                ExportFingerprint.make(takeID: take, source: source, options: ExportOptions(aspect: .portrait, edit: seen))
                    == ExportFingerprint.make(takeID: take, source: source, options: ExportOptions(aspect: .portrait, edit: edit))
            )
        }
    }

    @Test func seeingIsNoUndoStepAndUndoLeavesItSeen() {
        let document = EditDocument(montage())
        let first = UUID()
        document.see([first])
        #expect(document.edit.partsSeen == [first])
        #expect(!document.canUndo)
        #expect(document.hasUnsavedChanges, "kept by Done and the draft")
        document.changeEdit { $0.showsCaptions = true }
        let second = UUID()
        document.see([first, second])
        #expect(document.edit.partsSeen == [first, second])
        #expect(document.undo())
        #expect(document.edit.partsSeen == [first, second])
    }

    @Test func aVideoPutTogetherIsWhereTheEditStartsNotAStep() {
        let document = EditDocument(TakeEdit(sourceDuration: 20, aspect: .portrait))
        var assembled = montage()
        assembled.partsSeen = [UUID()]
        document.startAssembled(assembled)
        #expect(document.edit == assembled)
        #expect(!document.canUndo)
        #expect(document.hasUnsavedChanges)
    }
}
