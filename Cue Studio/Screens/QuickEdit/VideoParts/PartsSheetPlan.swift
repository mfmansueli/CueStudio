//
//  PartsSheetPlan.swift
//  Cue Studio
//

import Foundation

/// Before you edit from a video's parts (`TakeParts`): its rows in the script's order, whether it is needed at all, and the opening a
/// choice gives the editor. Free of SwiftUI so it can be tested.
nonisolated enum PartsSheetPlan {
    /// Only the first time a video in parts is put together: once one of its takes holds an edit of the parts, Edit video goes straight
    /// to the editor. Never for a take alone or a video of whole takes.
    static func needsSheet(_ parts: TakeParts) -> Bool {
        parts.isInParts && !allTakes(of: parts).contains { $0.edit?.partsSeen != nil }
    }

    /// The parts and what is missing between them, in the script's order. `script`: as it is now; nil reads the text a take read.
    static func rows(of parts: TakeParts, script: Script?) -> [PartsSheetRow] {
        var rows: [PartsSheetRow] = []
        // A take that jumped over a stretch plays in pieces, one row each; any other plays whole.
        let inPieces = Set(Dictionary(grouping: parts.parts, by: \.take.id).filter { $0.value.count > 1 }.keys)
        // The words the parts are in (`TakeParts`): the script now, else what the newest take read.
        var places = (script ?? allTakes(of: parts).max { $0.recordedAt < $1.recordedAt }?.scriptReference).map(ScriptTakePlaces.init)
        for position in 0...parts.parts.count {
            for missing in parts.missing where missing.position == position {
                let takes = missing.heldBy.sorted { $0.recordedAt > $1.recordedAt }
                rows.append(PartsSheetRow(
                    id: "missing-\(missing.start.paragraph)-\(missing.start.character)", opening: missing.opening, takes: takes, reason: nil,
                    kind: takes.isEmpty ? .notRecorded(missing.start) : .recorded, startsIncluded: false
                ))
            }
            guard position < parts.parts.count else { continue }
            let part = parts.parts[position]
            let isPiece = inPieces.contains(part.take.id)
            // A piece after the first says where it starts, not where its take did, and plays only its share of the take.
            let pieceOpening = part.piece > 0 ? opening(of: part, script: script ?? part.take.scriptReference) : nil
            let stopped = stoppedMidSentence(in: part, places: &places)
            let others = parts.parts.indices.filter { $0 != position }.compactMap { parts.parts[$0].words }
            rows.append(PartsSheetRow(
                id: "part-\(part.take.id.uuidString)" + (part.piece > 0 ? "-\(part.piece)" : ""),
                opening: pieceOpening ?? opening(of: part.take, script: script),
                takes: [part.take] + part.tries, reason: part.tries.isEmpty ? nil : part.reason, kind: .recorded, startsIncluded: true,
                isRewritten: part.isRewritten, words: isPiece ? part.spoken : nil,
                seconds: isPiece && parts.seconds.indices.contains(position) ? parts.seconds[position] : nil,
                stoppedMidSentence: stopped, saysAnotherPart: sayingAnotherPart([part.take] + part.tries, others: others, places: &places)
            ))
        }
        return rows
    }

    /// The editor's opening: each ticked part's chosen take, in order (the first is the take the edit is kept on), and every take the
    /// sheet showed as seen. Nil with nothing ticked.
    static func opening(
        rows: [PartsSheetRow], included: Set<String>, chosen: [String: UUID], cutsLongPauses: Bool
    ) -> PartsOpening? {
        let picked = rows.filter { $0.isRecorded && included.contains($0.id) }.compactMap { row -> (take: Take, words: Range<Int>?)? in
            guard let take = row.takes.first(where: { $0.id == chosen[row.id] }) ?? row.takes.first else { return nil }
            // Only the take that plays in pieces is cut; another try of the part plays whole.
            return (take, take.id == row.takes.first?.id ? row.words : nil)
        }
        guard !picked.isEmpty else { return nil }
        return PartsOpening(
            takes: picked.map(\.take), seen: rows.flatMap(\.takes).map(\.id), cutsLongPauses: cutsLongPauses, pieces: picked.map(\.words)
        )
    }

    /// The takes of `takes` heard stopping inside a sentence before the word `end` (a part's end): what they say of the part ends half way
    /// through a sentence. Only as Voice Following heard it (a text that only scrolled says nothing of what was said), and by the recorder's
    /// own rule (`ScriptSentences.next(afterStoppingAt:heard:)`): a sentence with a word or two left unheard counts as said.
    static func stoppedMidSentence(_ takes: [Take], before end: Int, places: inout ScriptTakePlaces) -> Set<UUID> {
        Set(takes.filter { take in
            guard take.reading?.followedVoice == true, let placed = places.place(take), !placed.isRewritten,
                  placed.stopped < min(end, places.now.count) else { return false }
            return places.now.sentence(around: placed.stopped).lowerBound < placed.stopped
        }.map(\.id))
    }

    /// The takes of `part` that stopped inside one of its sentences; none without its words.
    private static func stoppedMidSentence(in part: TakeParts.Part, places: inout ScriptTakePlaces?) -> Set<UUID> {
        guard let words = part.words, var here = places else { return [] }
        defer { places = here }
        return stoppedMidSentence([part.take] + part.tries, before: words.upperBound, places: &here)
    }

    /// The takes of `takes` that say one of the `others` (the other parts' words) from its start to its end: a whole take listed as a try of
    /// its longest part. A sentence a part says again from its start doesn't count.
    private static func sayingAnotherPart(_ takes: [Take], others: [Range<Int>], places: inout ScriptTakePlaces?) -> Set<UUID> {
        guard var here = places, !others.isEmpty else { return [] }
        defer { places = here }
        let margin = ScriptSentences.imprecision
        return Set(takes.filter { take in
            guard let placed = here.place(take) else { return false }
            return others.contains { placed.start <= $0.lowerBound + margin && placed.end >= $0.upperBound - margin }
        }.map(\.id))
    }

    /// Where `take` plays as `row` in its recording, what its preview shows: its piece's share of it by words when it is the take that plays
    /// in pieces (as Takes counts its length, `TakeParts.seconds`; the editor then cuts it where the words are heard, `PartPieceTimes.span`),
    /// the whole take otherwise, as the editor plays another try. `rows`: the sheet's, for the take's other pieces.
    static func stretch(of take: Take, in row: PartsSheetRow, among rows: [PartsSheetRow]) -> TimeSpan {
        guard take.id == row.takes.first?.id, let words = row.words else { return TimeSpan(start: 0, end: take.duration) }
        let pieces = rows.filter { $0.takes.first?.id == take.id }.compactMap(\.words)
        return PartPieceTimes.shared(words, among: pieces, skipped: PartPieceTimes.skipped(by: take), duration: take.duration)
    }

    /// What is written where `take` started reading, in the script as it is now (else in what it read).
    static func opening(of take: Take, script: Script?) -> String {
        guard let script = script ?? take.scriptReference else { return "" }
        let place = TakeParts.start(of: take, in: script) ?? .top
        return ScriptSentences(text: script.text, language: script.language).opening(at: place)
    }

    /// What is written where a piece of a take starts (`TakeParts.Part.words`, words of the script now); nil without its words.
    private static func opening(of piece: TakeParts.Part, script: Script?) -> String? {
        guard let words = piece.words, let script else { return nil }
        let sentences = ScriptSentences(text: script.text, language: script.language)
        return sentences.opening(at: sentences.words.place(ofWord: words.lowerBound))
    }

    private static func allTakes(of parts: TakeParts) -> [Take] {
        parts.parts.flatMap { [$0.take] + $0.tries } + parts.missing.flatMap(\.heldBy) + parts.unplaced
    }
}
