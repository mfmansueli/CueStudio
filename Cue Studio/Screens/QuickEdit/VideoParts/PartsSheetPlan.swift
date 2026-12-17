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
            rows.append(PartsSheetRow(
                id: "part-\(part.take.id.uuidString)", opening: opening(of: part.take, script: script), takes: [part.take] + part.tries,
                reason: part.tries.isEmpty ? nil : part.reason, kind: .recorded, startsIncluded: true, isRewritten: part.isRewritten
            ))
        }
        return rows
    }

    /// The editor's opening: each ticked part's chosen take, in order (the first is the take the edit is kept on), and every take the
    /// sheet showed as seen. Nil with nothing ticked.
    static func opening(
        rows: [PartsSheetRow], included: Set<String>, chosen: [String: UUID], cutsLongPauses: Bool
    ) -> PartsOpening? {
        let takes = rows.filter { $0.isRecorded && included.contains($0.id) }.compactMap { row in
            row.takes.first { $0.id == chosen[row.id] } ?? row.takes.first
        }
        guard !takes.isEmpty else { return nil }
        return PartsOpening(takes: takes, seen: rows.flatMap(\.takes).map(\.id), cutsLongPauses: cutsLongPauses)
    }

    /// What is written where `take` started reading, in the script as it is now (else in what it read).
    static func opening(of take: Take, script: Script?) -> String {
        guard let script = script ?? take.scriptReference else { return "" }
        let place = TakeParts.start(of: take, in: script) ?? .top
        return ScriptSentences(text: script.text, language: script.language).opening(at: place)
    }

    private static func allTakes(of parts: TakeParts) -> [Take] {
        parts.parts.flatMap { [$0.take] + $0.tries } + parts.missing.flatMap(\.heldBy) + parts.unplaced
    }
}
