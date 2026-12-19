//
//  QuickEditViewModel+NewParts.swift
//  Cue Studio
//

import Foundation

/// A video whose parts were put together, opened again after a new part was recorded: the new part goes in at its place in the script
/// (`PartsPlacement`), as one undo step. A new take of a part already in the edit doesn't go in by itself (the old one may be trimmed,
/// captioned, cut in several clips): the toast says once that it isn't in and that it is in + › Your takes. From then on it was offered
/// (`TakeEdit.partsSeen`), so it no longer keeps the video apart and Done holds the parts together again. A part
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
        // Before, the video stayed apart for good: Share asked to put the parts together, and the editor changed nothing (19/12/2026).
        let tries = PartsPlacement.newTries(of: video, playing: playing, seen: Set(seen + [take.id]))
        document.see(tries)
        // One the creator already put in from Your takes plays: nothing to say.
        let recordedAgain = tries.contains { !playing.contains($0) }
        guard !new.isEmpty else {
            if recordedAgain { toast.show(PartsWords.recordedAgain, kind: .problem, duration: Self.recordedAgainDuration) }
            return []
        }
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
        let repeats = inOrder ? await repeatsAround(new.map(\.take), in: video) : []
        guard !isClosed else { return [] }
        var placed = brought.clips.map { clip in
            var clip = clip
            if let position = new.first(where: { $0.take.id == clip.source.takeID })?.position {
                clip.index = PartsPlacement.index(for: position, among: positions)
            }
            return clip
        }
        // A half sentence said twice where a new part meets its neighbour: cut in the same step (`JoinRepeat`).
        for (takeID, end) in repeats {
            if let index = placed.firstIndex(where: { $0.source.takeID == takeID }) {
                placed[index].part = TimeSpan(start: placed[index].part?.start ?? 0, end: min(end, placed[index].part?.end ?? end))
            } else {
                let source = takeID == take.id ? nil : next.sources.first { $0.takeID == takeID }?.id
                if takeID == take.id || source != nil { _ = Self.cutRepeat(of: source, at: end, in: &next) }
            }
        }
        next.insertClips(placed)
        document.changeEdit { $0 = next }
        // Offered for good: Undo takes the clip out, never the part's being seen (an undo step doesn't carry it), so it never comes back.
        document.see(new.map(\.take.id))
        if !brought.failures.isEmpty {
            toast.show(PartsWords.notFound(brought.failures.count), kind: .problem)
        } else if recordedAgain {
            var undo = session.undoAction
            undo.mayGoUnder = true
            toast.show(PartsWords.newPartAndRecordedAgain, duration: Self.recordedAgainDuration, action: undo)
        } else {
            clips.sayUndoable(inOrder ? PartsWords.newPartInOrder : PartsWords.newPartAtTheEnd)
        }
        return placed.map(\.source.id)
    }

    /// Long enough to read where the new take is: the editor's usual 2 s aren't.
    private static let recordedAgainDuration: Duration = .seconds(6)

    /// Where each take ends that a new part (`new`) or the part after it says again from inside its last sentence, among the parts that
    /// play in the script's order once the new ones are in. A take in pieces is left to its pieces.
    private func repeatsAround(_ new: [Take], in video: TakeParts) async -> [(take: UUID, end: TimeInterval)] {
        let newIDs = Set(new.map(\.id))
        let playing = Set([take.id] + edit.sources.compactMap(\.takeID)).union(newIDs)
        let counts = Dictionary(video.parts.map { ($0.take.id, 1) }, uniquingKeysWith: +)
        let inEdit = video.parts.map(\.take).filter { playing.contains($0.id) && counts[$0.id] == 1 }
        var found: [(take: UUID, end: TimeInterval)] = []
        for (one, other) in zip(inEdit, inEdit.dropFirst()) where newIDs.contains(one.id) || newIDs.contains(other.id) {
            if let end = await repeatEnds(of: [one, other])[0] { found.append((one.id, end)) }
        }
        return found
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
