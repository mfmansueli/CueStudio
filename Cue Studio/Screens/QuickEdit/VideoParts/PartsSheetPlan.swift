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
            rows.append(PartsSheetRow(
                id: "part-\(part.take.id.uuidString)" + (part.piece > 0 ? "-\(part.piece)" : ""),
                opening: pieceOpening ?? opening(of: part.take, script: script),
                takes: [part.take] + part.tries, reason: part.tries.isEmpty ? nil : part.reason, kind: .recorded, startsIncluded: true,
                isRewritten: part.isRewritten, words: isPiece ? part.spoken : nil,
                seconds: isPiece && parts.seconds.indices.contains(position) ? parts.seconds[position] : nil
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
