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

    /// Puts the parts together, once: a draft left from before, or an edit that already has them, opens as it was.
    func assembleParts(restored: Bool) async {
        guard let parts = partsOpening, !restored, edit.partsSeen == nil else { return }
        let brought = await clips.bring(parts.takes.filter { $0.id != take.id })
        guard !isClosed else { return }
        var assembled = edit
        assembled.insertClips(brought.clips)
        assembled.partsSeen = Array(Set(parts.seen + parts.takes.map(\.id)).subtracting([take.id])).sorted { $0.uuidString < $1.uuidString }
        document.startAssembled(assembled)
        if !brought.failures.isEmpty { toast.show(PartsWords.notFound(brought.failures.count), kind: .problem) }
        partsAssembled = true
    }

    /// Once the editor is ready: Cut long pauses, when asked.
    func cleanUpAssembledParts() {
        guard partsAssembled, partsOpening?.cutsLongPauses == true else { return }
        startJob { [weak self] in await self?.clips.cutLongPauses() }
    }
}
