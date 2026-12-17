//
//  QuickEditViewModel+NewParts.swift
//  Cue Studio
//

import Foundation

/// A video whose parts were put together, opened again after a new part was recorded: the new part goes in at its place in the script
/// (`PartsPlacement`), as one undo step. A new take of a part already in the edit doesn't go in by itself: it waits in Replace.
extension QuickEditViewModel {
    /// - Returns: the new clips' recordings (`ClipSource.id`), for their captions once the editor is ready.
    @discardableResult
    func bringNewParts() async -> [UUID] {
        guard partsOpening == nil, let seen = edit.partsSeen, TakeContinuation.isEnabled else { return [] }
        let video = takes.parts(of: take, script: library.script(id: take.scriptID))
        guard video.isInParts else { return [] }
        let playing = Set([take.id] + edit.sources.compactMap(\.takeID))
        let new = PartsPlacement.newParts(of: video, playing: playing, seen: Set(seen + [take.id]))
        guard !new.isEmpty else { return [] }
        let brought = await clips.bring(new.map(\.take))
        guard !isClosed else { return [] }
        let positions = edit.timeline.segments.map { segment in
            let takeID = if let source = segment.sourceID { edit.sources.first { $0.id == source }?.takeID } else { take.id }
            return partPosition(of: takeID, in: video)
        }
        let inOrder = PartsPlacement.isInScriptOrder(positions)
        let placed = brought.clips.map { clip in
            var clip = clip
            if let position = new.first(where: { $0.take.id == clip.source.takeID })?.position {
                clip.index = PartsPlacement.index(for: position, among: positions)
            }
            return clip
        }
        document.changeEdit { $0.insertClips(placed) }
        // Offered for good: Undo takes the clip out, never the part's being seen (an undo step doesn't carry it), so it never comes back.
        document.see(new.map(\.take.id))
        if !brought.failures.isEmpty {
            toast.show(PartsWords.notFound(brought.failures.count), kind: .problem)
        } else {
            clips.sayUndoable(inOrder ? PartsWords.newPartInOrder : PartsWords.newPartAtTheEnd)
        }
        return placed.map(\.source.id)
    }
    private func partPosition(of takeID: UUID?, in video: TakeParts) -> Int? {
        guard let takeID else { return nil }
        return video.parts.firstIndex { $0.take.id == takeID || $0.tries.contains { $0.id == takeID } }
    }
}
