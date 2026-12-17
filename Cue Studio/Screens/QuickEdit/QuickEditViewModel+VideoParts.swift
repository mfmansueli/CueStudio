//
//  QuickEditViewModel+VideoParts.swift
//  Cue Studio
//

import Foundation

/// A video recorded in parts, opened the first time (`PartsOpening`): every part after this take goes in, in the script's order, as
/// where the edit starts (no undo step takes the parts apart), then long pauses are cut when the creator asked, as one undo step.
extension QuickEditViewModel {
    /// The opening card's words while the parts are put together; nil for a take opened on its own.
    var partsOpeningTitle: String? {
        guard let parts = partsOpening, parts.takes.count > 1, edit.partsSeen == nil else { return nil }
        return PartsWords.puttingTogether(parts.takes.count)
    }

    /// Puts the parts together, once: an edit or a draft that already has them opens as it was. A draft of this part edited alone
    /// (left before the other parts were recorded) gets them on top, as an undo step after its own.
    func assembleParts() async {
        guard let parts = partsOpening, edit.partsSeen == nil else { return }
        // The take the edit is kept on plays where its part is: the parts before it go in before it.
        let home = parts.takes.firstIndex { $0.id == take.id } ?? 0
        let others = parts.takes.enumerated().filter { $0.element.id != take.id }
        let brought = await clips.bring(others.map(\.element))
        guard !isClosed else { return }
        let before = Set(others.filter { $0.offset < home }.map(\.element.id))
        let placed = brought.clips.map { clip in
            var clip = clip
            clip.index = clip.source.takeID.map(before.contains) == true ? 0 : .max
            return clip
        }
        let seen = Array(Set(parts.seen + parts.takes.map(\.id)).subtracting([take.id])).sorted { $0.uuidString < $1.uuidString }
        if document.history.canUndo || document.history.canRedo {
            // A draft of this part edited alone: its steps stay, and the parts come in on top of them.
            document.changeEdit { $0.insertClips(placed) }
        } else {
            var assembled = edit
            assembled.insertClips(placed)
            document.startAssembled(assembled)
        }
        document.see(seen)
        if !brought.failures.isEmpty { toast.show(PartsWords.notFound(brought.failures.count), kind: .problem) }
        partsAssembled = true
    }

    /// Once the editor is ready: Cut long pauses, when asked.
    func cleanUpAssembledParts() {
        guard partsAssembled, partsOpening?.cutsLongPauses == true else { return }
        startJob { [weak self] in await self?.clips.cutLongPauses() }
    }
}
