//
//  BestTakeMarking.swift
//  Cue Studio
//

import Foundation

/// The star, wherever the creator gives it (the review, "Pick your best take", a video's menu in Takes), and what its toast says: where the
/// video went, and, when it left other takes behind, a button that deletes them at once, with the same Undo as every delete. Nothing is
/// deleted without that tap.
@MainActor
struct BestTakeMarking {
    let takes: TakeLibraryService
    let drafts: QuickEditDraftStoring
    let toast: ToastService
    /// The script a take was read from, as it is now.
    let script: (UUID?) -> Script?

    /// How long the toast stays with the button: two things to read before the tap.
    static let offerDuration: Duration = .seconds(6)

    /// Marks `id` as the best take of its video and says where the video is now.
    /// - Parameter isInUse: a take that can't go when the button is tapped (the review has it in the editor, or exports it): it stays.
    /// - Parameter onDeleted: the best take and the takes just deleted, for a screen that may be showing one of them.
    func mark(
        _ id: UUID, isInUse: @escaping @MainActor (UUID) -> Bool = { _ in false },
        onDeleted: @escaping @MainActor (Take, Set<UUID>) -> Void = { _, _ in }
    ) {
        guard let take = takes.take(id: id) else { return }
        let before = stage(of: take)
        takes.setBest(id, isBest: true, script: script(take.scriptID))
        let after = stage(of: take)
        // A part's star picks among its tries and moves nothing.
        let message = BestTakeWords.marked(movedTo: after == before || isInParts(take) ? nil : after)
        let others = others(besides: take)
        let bytes = takes.recordedBytes(of: others)
        guard !others.isEmpty, bytes > 0 else { return toast.show(message) }
        let offered = Set(others.map(\.id))
        let title = BestTakeWords.deleteOthers(others.count, bytes: bytes)
        toast.show(message, duration: Self.offerDuration, action: ToastAction(title: title, mayGoUnder: true) {
            // Only what the button named, and only while it is still left behind: an edit opened on one meanwhile keeps it.
            let going = self.others(besides: take).map(\.id).filter { offered.contains($0) && !isInUse($0) }
            guard let best = takes.take(id: id), !going.isEmpty else { return }
            TakeDeletion(takes: takes, toast: toast).delete(going, saying: BestTakeWords.deleted)
            onDeleted(best, Set(going))
        })
    }

    /// Takes the star off `id`, and says it when its video is to pick again. Returns whether it is.
    @discardableResult
    func unmark(_ id: UUID) -> Bool {
        guard let take = takes.take(id: id) else { return false }
        let before = stage(of: take)
        takes.setBest(id, isBest: false, script: script(take.scriptID))
        guard before != .pick, stage(of: take) == .pick else { return false }
        toast.show(BestTakeWords.back(in: .pick))
        return true
    }

    private func others(besides take: Take) -> [Take] {
        OtherTakes.deletable(besides: take.id, in: takes.siblings(of: take), script: script(take.scriptID)) { drafts.hasDraft(for: $0) }
    }

    private func isInParts(_ take: Take) -> Bool {
        OtherTakes.isInParts(takes.siblings(of: take), script: script(take.scriptID))
    }

    private func stage(of take: Take) -> TakeStage {
        TakeStage(video: takes.siblings(of: take), hasDraft: { drafts.hasDraft(for: $0) }, script: script(take.scriptID))
    }
}
