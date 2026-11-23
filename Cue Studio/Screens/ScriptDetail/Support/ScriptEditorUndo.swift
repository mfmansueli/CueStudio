//
//  ScriptEditorUndo.swift
//  Cue Studio
//

import Foundation
import Observation

/// Undo and Redo for the script page's text, for the buttons on the cues bar: they take back (or put back) what the creator typed,
/// deleted, or dropped in from the bar, through the text view's own undo manager. The editor hands it the manager when the keyboard
/// comes up; `canUndo` and `canRedo` follow it live (its notifications, and the editor's own changes, which it reports).
///
/// The page's history comes after it (`followPage`, the window's undo manager, where a tool's rewrite of the whole script is a step:
/// `ScriptDetailViewModel+RewriteUndo`): once the letters typed since are all taken back, ↶ takes back the rewrite. Each text view has an undo
/// manager of its own (measured on iOS 27, 23/11/2026), so the two are always apart.
@Observable
final class ScriptEditorUndo {
    private(set) var canUndo = false
    private(set) var canRedo = false

    @ObservationIgnored private weak var manager: UndoManager?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private weak var pageManager: UndoManager?
    @ObservationIgnored private var pageObservers: [NSObjectProtocol] = []
    /// ↶ or ↷ just took a step of the page's history: the words it brings are the page's, put in whole (`takePageStep`), never typed into
    /// the text view as an edit of its own (that edit would be ↶'s next step, and the keyboard retyped the words: "I've" came back "I’ve").
    @ObservationIgnored private var pageStepPending = false

    /// Notifications after which what can be undone may have changed.
    private static let changes: [Notification.Name] = [
        .NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange, .NSUndoManagerCheckpoint,
    ]

    init() {}

    isolated deinit {
        stopObserving()
        Self.remove(pageObservers)
    }

    /// Follows `manager` (the text view's, once it is on screen).
    func attach(_ manager: UndoManager?) {
        guard manager !== self.manager else {
            refresh()
            return
        }
        stopObserving()
        self.manager = manager
        if let manager { observers = observe(manager) }
        refresh()
    }

    /// Follows the page's own history (the window's undo manager) after the text view's.
    func followPage(_ manager: UndoManager?) {
        guard manager !== pageManager else { return }
        Self.remove(pageObservers)
        pageObservers = []
        pageManager = manager
        if let manager { pageObservers = observe(manager) }
        refresh()
    }

    /// The editor is gone: nothing to undo from the bar until another one attaches.
    func detach(from manager: UndoManager?) {
        guard manager === self.manager else { return }
        stopObserving()
        self.manager = nil
        refresh()
    }

    func refresh() {
        let undo = manager?.canUndo == true || pageManager?.canUndo == true
        let redo = manager?.canRedo == true || pageManager?.canRedo == true
        if undo != canUndo { canUndo = undo }
        if redo != canRedo { canRedo = redo }
    }

    /// The text view's last step, or the page's once the text view has none.
    func undo() {
        if let manager, manager.canUndo {
            manager.undo()
        } else if let pageManager, pageManager.canUndo {
            pageStepPending = true
            pageManager.undo()
        }
        refresh()
    }

    /// The page's step put back first when it is the one just taken back (the text view has nothing to redo), else the text view's.
    func redo() {
        if let manager, manager.canRedo {
            manager.redo()
        } else if let pageManager, pageManager.canRedo {
            pageStepPending = true
            pageManager.redo()
        }
        refresh()
    }

    /// Whether the words the editor is about to take are a step of the page's history (asked once, by the editor, when they come).
    func takePageStep() -> Bool {
        defer { pageStepPending = false }
        return pageStepPending
    }

    private func observe(_ manager: UndoManager) -> [NSObjectProtocol] {
        Self.changes.map { name in
            NotificationCenter.default.addObserver(forName: name, object: manager, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    private func stopObserving() {
        Self.remove(observers)
        observers = []
    }

    private static func remove(_ observers: [NSObjectProtocol]) {
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}
