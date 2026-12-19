//
//  TakeDeletion.swift
//  Cue Studio
//

import Foundation

/// Takes deleted at once, with no question: the toast's Undo brings them all back as they were (their edits with them, and the drafts, which
/// stay on disk meanwhile). Their files go for good only once the Undo is out of reach (`TakeLibraryService.awaitPurge`).
@MainActor
struct TakeDeletion {
    let takes: TakeLibraryService
    let toast: ToastService

    /// - Parameters:
    ///   - message: the toast, from how many were deleted.
    ///   - onUndo: the takes are back, for a screen that shows them.
    func delete(_ ids: [UUID], saying message: (Int) -> String, onUndo: @escaping @MainActor () -> Void = {}) {
        let removed = ids.compactMap { takes.remove($0) }
        guard !removed.isEmpty else { return }
        for take in removed { takes.awaitPurge(take) }
        toast.show(message(removed.count), action: ToastAction(title: String(localized: "Undo")) {
            // Back in the opposite order they left, so each lands where it was.
            for take in removed.reversed() { takes.restore(take) }
            onUndo()
        })
        toast.onLeave(of: toast.pill) {
            for take in removed { takes.purgeAwaiting(take.take.id) }
        }
    }
}
