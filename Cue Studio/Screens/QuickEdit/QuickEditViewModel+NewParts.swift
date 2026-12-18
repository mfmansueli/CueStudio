//
//  QuickEditViewModel+NewParts.swift
//  Cue Studio
//

import Foundation

/// A video whose parts were put together, opened again after a new part was recorded: the new part goes in at its place in the script
/// (`PartsPlacement`), as one undo step. A new take of a part already in the edit doesn't go in by itself: it waits in Replace. A part
/// that goes between two pieces of a take (a stretch it went over, words written into it) cuts that take's clips there first, as the
/// first opening cuts it (`PartPieceTimes`), in the same step.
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
        let pieces = await piecesAround(new.map(\.position), in: video)
        let brought = await clips.bring(new.map(\.take))
        guard !isClosed else { return [] }
        var next = edit
        for cut in pieces.cuts {
            let source = cut.take == take.id ? nil : next.sources.first { $0.takeID == cut.take }?.id
            if cut.take == take.id || source != nil { next.timeline.cutPieces(of: source, between: cut.first, and: cut.second) }
        }
        let positions = next.timeline.segments.map { segment in
            let takeID = if let source = segment.sourceID { next.sources.first { $0.id == source }?.takeID } else { take.id }
            return partPosition(of: takeID, playing: segment.span, in: video, pieces: pieces.times)
        }
        let inOrder = PartsPlacement.isInScriptOrder(positions)
        let placed = brought.clips.map { clip in
            var clip = clip
            if let position = new.first(where: { $0.take.id == clip.source.takeID })?.position {
                clip.index = PartsPlacement.index(for: position, among: positions)
            }
            return clip
        }
        next.insertClips(placed)
        document.changeEdit { $0 = next }
        // Offered for good: Undo takes the clip out, never the part's being seen (an undo step doesn't carry it), so it never comes back.
        document.see(new.map(\.take.id))
        if !brought.failures.isEmpty {
            toast.show(PartsWords.notFound(brought.failures.count), kind: .problem)
        } else {
            clips.sayUndoable(inOrder ? PartsWords.newPartInOrder : PartsWords.newPartAtTheEnd)
        }
        return placed.map(\.source.id)
    }
    /// The part a clip plays: for a take in pieces, the piece whose stretch holds the middle of the clip's.
    private func partPosition(of takeID: UUID?, playing span: TimeSpan, in video: TakeParts, pieces: [Int: TimeSpan]) -> Int? {
        guard let takeID else { return nil }
        let indices = video.parts.indices.filter { video.parts[$0].take.id == takeID || video.parts[$0].tries.contains { $0.id == takeID } }
        let middle = (span.start + span.end) / 2
        let inPieces = indices.filter { pieces[$0] != nil }
        guard inPieces.count > 1 else { return indices.first }
        return inPieces.first { pieces[$0].map { middle < $0.end } ?? false } ?? inPieces.last
    }

    /// The takes in pieces in `video` that play in the edit: where each piece is (by index of `video.parts`), and the cuts a new part at
    /// `positions` needs: between two pieces of one take that it goes between.
    private func piecesAround(
        _ positions: [Int], in video: TakeParts
    ) async -> (times: [Int: TimeSpan], cuts: [(take: UUID, first: TimeSpan, second: TimeSpan)]) {
        let playing = Set([take.id] + edit.sources.compactMap(\.takeID))
        var times: [Int: TimeSpan] = [:]
        var cuts: [(take: UUID, first: TimeSpan, second: TimeSpan)] = []
        for takeID in Set(video.parts.map(\.take.id)) where playing.contains(takeID) {
            let indices = video.parts.indices.filter { video.parts[$0].take.id == takeID && video.parts[$0].spoken != nil }
            guard indices.count > 1, let first = indices.first, !isClosed else { continue }
            // Its length as the edit plays it: the recording's own, which the clips' ends are of.
            let length = takeID == take.id ? edit.timeline.sourceDuration : edit.sources.first { $0.takeID == takeID }?.duration
            let spans = await pieceTimes(
                of: video.parts[first].take, pieces: indices.compactMap { video.parts[$0].spoken }, duration: length
            )
            for (index, span) in zip(indices, spans) { times[index] = span }
            for (one, other) in zip(indices, indices.dropFirst()) where positions.contains(where: { one < $0 && $0 < other }) {
                if let first = times[one], let second = times[other] { cuts.append((takeID, first, second)) }
            }
        }
        return (times, cuts)
    }
}
