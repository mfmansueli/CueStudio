//
//  ScriptDetailViewModel+RewriteUndo.swift
//  Cue Studio
//

import Foundation

/// A tool's rewrite of the whole script (Improve, a hook, Add disclosure) is one step of the window's undo history, named for what it did:
/// ⌘Z on an iPad's keyboard, the cues bar's ↶ (`ScriptEditorUndo`) and the toast's Undo take it back, and ⌘⇧Z puts it back, each with the
/// script's version as it was. Only while the page is exactly as the step left it: the creator's next edit ends it (the text view's own undo
/// has those letters), and so does leaving the page, so ⌘Z elsewhere never changes a script out of sight.
extension ScriptDetailViewModel {
    /// The words and version on either side of a rewrite.
    struct RewriteState: Equatable {
        let text: String
        let version: Int
    }

    /// The rewrite from `before` to `after` is on the page: its undo goes into the history, while the page is on screen.
    func registerRewrite(from before: RewriteState, to after: RewriteState, named name: String) {
        forgetRewrite()
        guard isOnScreen, let undoManager else { return }
        undoableRewrite = after.text
        undoManager.registerUndo(withTarget: self) { model in
            model.put(before, over: after, named: name, isUndo: true)
        }
        undoManager.setActionName(name)
    }

    /// The toast's Undo: through the history while the rewrite is its last step (so ⌘⇧Z can put it back), otherwise the old words straight back.
    func undoRewrite(back before: RewriteState) {
        if let undoManager, undoableRewrite != nil, undoableRewrite == page.text, undoManager.canUndo {
            undoManager.undo()
            return
        }
        forgetRewrite()
        restore(before)
        toast.show(String(localized: "Undone"))
    }

    /// Something else changed the words (the creator typed, the page went): the rewrite can't be taken back from the history any more. The whole
    /// history goes: nothing else in Cue writes to the window's (each text field keeps its own), and taking out only this page's actions leaves
    /// their empty step behind, which still says there is something to undo.
    func forgetRewrite() {
        guard undoableRewrite != nil else { return }
        undoableRewrite = nil
        undoManager?.removeAllActions()
    }

    /// The creator edited the page: a rewrite still in the history ends there.
    func noteEditAfterRewrite() {
        guard let undoableRewrite, undoableRewrite != page.text else { return }
        forgetRewrite()
    }

    /// One step of the history: `state` comes back, and the way to `other` goes in its place (undo makes redo, redo makes undo).
    private func put(_ state: RewriteState, over other: RewriteState, named name: String, isUndo: Bool) {
        guard isOnScreen else { return }
        restore(state)
        if !isUndo { library.flagForFactCheckAfterRewrite(scriptID) }
        undoableRewrite = state.text
        undoManager?.registerUndo(withTarget: self) { model in
            model.put(other, over: state, named: name, isUndo: !isUndo)
        }
        undoManager?.setActionName(name)
        if isUndo { toast.show(String(localized: "Undone")) }
    }

    /// The words and version of `state`, saved and on the page.
    private func restore(_ state: RewriteState) {
        library.update(scriptID) { script in
            script.text = state.text
            script.version = state.version
        }
        library.clearFactCheckIfReviewed(scriptID)
        syncPage()
    }
}
