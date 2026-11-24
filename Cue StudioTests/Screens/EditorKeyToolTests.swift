//
//  EditorKeyToolTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// The editor's tools a hardware keyboard reaches from the menu bar (Split ⌘B, Duplicate ⌘D, Delete ⌫), found by what they do on whatever
/// bar is up.
@MainActor
struct EditorKeyToolTests {
    private func item(_ action: EditorAction, style: EditorToolbarItem.Style = .normal) -> EditorToolbarItem {
        EditorToolbarItem(id: "\(action)", label: "", systemImage: "circle", style: style, action: action)
    }

    @Test func eachKeyFindsItsToolOnEveryBar() {
        for action in [EditorAction.splitClip, .splitCaption, .splitMedia] {
            #expect(EditorKeyTool.split.matches(item(action)))
            #expect(!EditorKeyTool.duplicate.matches(item(action)))
        }
        for action in [EditorAction.duplicateClip, .duplicateText, .duplicateMedia] {
            #expect(EditorKeyTool.duplicate.matches(item(action)))
            #expect(!EditorKeyTool.split.matches(item(action)))
        }
        #expect(EditorKeyTool.delete.matches(item(.splitClip, style: .destructive)), "Delete is the pinned tool, whatever it deletes")
        #expect(!EditorKeyTool.delete.matches(item(.duplicateClip)))
    }
}
