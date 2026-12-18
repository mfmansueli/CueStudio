//
//  TakesLeftToRecord.swift
//  Cue Studio
//

import Foundation

/// Whether a script recorded in parts has more to record, for its page's button ("Continue"). The page asks each time it is drawn, so the last
/// answer is kept until the words or the takes change.
nonisolated struct TakesLeftToRecord {
    private struct Asked: Equatable {
        let text: String
        let language: CueLanguage?
        let takes: [UUID]
        let star: UUID?
    }

    private var last: (asked: Asked, answer: Bool)?

    /// - Parameters:
    ///   - takes: all of the script's takes, newest first; the ones recorded for its network count, which is the one its page records for.
    mutating func answer(for script: Script, takes: [Take]) -> Bool {
        let row = TakeVideoKey.current(ofScript: script.id, platform: script.platform, in: takes).takes(in: takes)
        guard let newest = row.max(by: { $0.recordedAt < $1.recordedAt }), newest.part != nil else { return false }
        let asked = Asked(text: script.text, language: script.language, takes: row.map(\.id), star: row.first(where: \.isBest)?.id)
        if let last, last.asked == asked { return last.answer }
        let answer = TakeParts(of: newest, among: row, script: script).next != nil
        last = (asked, answer)
        return answer
    }
}
