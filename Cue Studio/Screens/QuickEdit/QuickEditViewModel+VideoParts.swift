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
        // The take the edit is kept on plays where its part is (its first piece, for a take in pieces): the parts before it go in before it.
        let home = parts.takes.firstIndex { $0.id == take.id } ?? 0
        let others = parts.takes.indices.filter { $0 != home }
        let pieces = await pieceSpans(of: parts)
        let brought = await clips.bring(others.map { parts.takes[$0] })
        guard !isClosed else { return }
        // `bring` keeps the order asked for, without the takes it couldn't read.
        let failed = Set(brought.failures.map(\.take.id))
        var remaining = brought.clips[...]
        var placed: [ClipInsertion] = []
        for index in others where !failed.contains(parts.takes[index].id) {
            guard var clip = remaining.popFirst() else { break }
            clip.index = index < home ? 0 : .max
            clip.part = pieces[index]
            placed.append(clip)
        }
        let seen = Array(Set(parts.seen + parts.takes.map(\.id)).subtracting([take.id])).sorted { $0.uuidString < $1.uuidString }
        let homePiece = pieces[home]
        if document.history.canUndo || document.history.canRedo {
            // A draft of this part edited alone: its steps stay, and the parts come in on top of them.
            document.changeEdit { edit in
                edit.insertClips(placed)
                Self.trimHome(of: &edit, to: homePiece)
            }
        } else {
            var assembled = edit
            assembled.insertClips(placed)
            Self.trimHome(of: &assembled, to: homePiece)
            document.startAssembled(assembled)
        }
        document.see(seen)
        if !brought.failures.isEmpty { toast.show(PartsWords.notFound(brought.failures.count), kind: .problem) }
        partsAssembled = true
    }

    /// Where each piece of a take in pieces plays in its recording (`PartsOpening.pieces`, by index of `parts.takes`): from the words
    /// heard in it lined up with the text it read (`PartPieceTimes.span`), else its share of the take by words. None for a take that
    /// plays whole.
    private func pieceSpans(of parts: PartsOpening) async -> [Int: TimeSpan] {
        let pieced = parts.takes.indices.filter { parts.piece(at: $0) != nil }
        guard !pieced.isEmpty else { return [:] }
        let language = clips.cleanUpRequest(of: nil).language
        var heard: [UUID: [CaptionWord]] = [:]
        var spans: [Int: TimeSpan] = [:]
        for index in pieced {
            guard let words = parts.piece(at: index), !isClosed else { continue }
            let piecedTake = parts.takes[index]
            // The words it read, as it read them: its pieces count them.
            let read = piecedTake.scriptReference
            let tokens = read.map { ScriptSentences(text: $0.text, language: $0.language).words.tokens } ?? []
            if heard[piecedTake.id] == nil, !tokens.isEmpty {
                heard[piecedTake.id] = await editing.spokenWords(
                    ofVideoAt: takes.videoURL(for: piecedTake), language: language, script: read?.text ?? ""
                ) ?? []
            }
            let all = parts.takes.indices.filter { parts.takes[$0].id == piecedTake.id }.compactMap { parts.piece(at: $0) }
            spans[index] = PartPieceTimes.span(
                of: words, script: tokens, heard: heard[piecedTake.id] ?? [], language: read?.language, duration: piecedTake.duration
            ) ?? PartPieceTimes.shared(words, among: all, duration: piecedTake.duration)
        }
        return spans
    }

    /// The take the edit is kept on, cut to its piece: only while it plays as one clip (a draft that already cut it stays as it is).
    private static func trimHome(of edit: inout TakeEdit, to piece: TimeSpan?) {
        guard let piece, edit.timeline.segments.filter({ $0.sourceID == nil }).count == 1,
              let home = edit.timeline.segments.first(where: { $0.sourceID == nil }) else { return }
        _ = edit.timeline.trimSegment(id: home.id, edge: .end, toSource: piece.end)
        _ = edit.timeline.trimSegment(id: home.id, edge: .start, toSource: piece.start)
    }

    /// Once the editor is ready: Cut long pauses, when asked.
    func cleanUpAssembledParts() {
        guard partsAssembled, partsOpening?.cutsLongPauses == true else { return }
        startJob { [weak self] in await self?.clips.cutLongPauses() }
    }
}
