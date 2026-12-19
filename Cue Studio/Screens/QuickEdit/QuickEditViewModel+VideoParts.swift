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
        let repeats = await repeatEnds(of: parts.takes, skipping: Set(pieces.keys))
        let brought = await clips.bring(others.map { parts.takes[$0] })
        guard !isClosed else { return }
        // `bring` keeps the order asked for, without the takes it couldn't read.
        let failed = Set(brought.failures.map(\.take.id))
        var remaining = brought.clips[...]
        var placed: [ClipInsertion] = []
        // Each part's recording in the edit (nil: the take's own), for the half sentences said twice.
        var sources: [Int: UUID?] = [home: nil]
        for index in others where !failed.contains(parts.takes[index].id) {
            guard var clip = remaining.popFirst() else { break }
            clip.index = index < home ? 0 : .max
            clip.part = pieces[index]
            placed.append(clip)
            sources[index] = .some(clip.source.id)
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
        // Its own undo step, after the parts: one Undo brings the half sentences back.
        let cut = cutRepeats(repeats, sources: sources)
        if !brought.failures.isEmpty {
            toast.show(PartsWords.notFound(brought.failures.count), kind: .problem)
        } else if cut > 0 {
            clips.sayUndoable(PartsWords.repeatsCut(cut))
        }
        partsAssembled = true
    }

    /// Where each piece of a take in pieces plays in its recording (`PartsOpening.pieces`, by index of `parts.takes`). None for a take
    /// that plays whole.
    private func pieceSpans(of parts: PartsOpening) async -> [Int: TimeSpan] {
        var spans: [Int: TimeSpan] = [:]
        for takeID in Set(parts.takes.map(\.id)) {
            let indices = parts.takes.indices.filter { parts.takes[$0].id == takeID && parts.piece(at: $0) != nil }
            guard let first = indices.first, !isClosed else { continue }
            let times = await pieceTimes(of: parts.takes[first], pieces: indices.compactMap { parts.piece(at: $0) })
            for (index, time) in zip(indices, times) { spans[index] = time }
        }
        return spans
    }

    /// Where each of `pieces` (`TakeParts.Part.spoken`: words of the text `take` read, its `scriptReference`) plays in the take: from
    /// the words heard in it lined up with that text (`PartPieceTimes.span`), else its share of the take by words. In the order given.
    /// - Parameter duration: the recording's length as the edit has it; nil: the take's.
    func pieceTimes(of take: Take, pieces: [Range<Int>], duration: TimeInterval? = nil) async -> [TimeSpan] {
        let duration = duration ?? take.duration
        let heard = await heardWords(of: take)
        return pieces.map { words in
            PartPieceTimes.span(of: words, script: heard.tokens, heard: heard.words, language: take.scriptReference?.language, duration: duration)
                ?? PartPieceTimes.shared(words, among: pieces, skipped: Self.skippedWords(of: take), duration: duration)
        }
    }

    /// The stretches `take` jumped over (`TakeReading.skipped`, a drag forward), in words of the text it read, as `ScriptTakePlaces` places
    /// them (from the sentence after it stopped to the one it read on from), with the raw places too: they take no share of its length.
    static func skippedWords(of take: Take) -> [Range<Int>] {
        guard let read = take.scriptReference, let reading = take.reading, let skips = reading.skipped else { return [] }
        let sentences = ScriptSentences(text: read.text, language: read.language)
        return skips.map { skip in
            let from = sentences.words.word(at: skip.from), to = sentences.words.word(at: skip.to)
            let lower = min(from, sentences.next(afterStoppingAt: from, heard: reading.followedVoice))
            return lower..<max(lower + 1, to, sentences.start(near: to))
        }
    }

    /// The words of the text `take` read (`Take.scriptReference`), and the words heard in its recording; none without a text or a hearing.
    func heardWords(of take: Take) async -> (tokens: [String], words: [CaptionWord]) {
        let read = take.scriptReference
        let tokens = read.map { ScriptSentences(text: $0.text, language: $0.language).words.tokens } ?? []
        guard !tokens.isEmpty else { return ([], []) }
        let heard = await editing.spokenWords(
            ofVideoAt: takes.videoURL(for: take), language: clips.cleanUpRequest(of: nil).language, script: read?.text ?? ""
        )
        return (tokens, heard ?? [])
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
        jobs.start(.pauses) { [weak self] _ in await self?.clips.cutLongPauses() }
    }
}
