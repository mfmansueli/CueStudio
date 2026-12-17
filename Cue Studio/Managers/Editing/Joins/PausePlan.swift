//
//  PausePlan.swift
//  Cue Studio
//

import Foundation

/// How long a pause a join keeps, from the script's punctuation after the last word before it: a breath with no mark, a short
/// rest at a comma, a full stop's longer one, a paragraph's longest. What's cut beyond it is filled by `RoomTone`.
nonisolated enum PausePlan {
    enum Mark: String, CaseIterable, Sendable {
        case unmarked, comma, sentence, paragraph
    }

    /// The mark after `word` (its last character), `paragraph` when the script breaks the line after it.
    static func mark(after word: String, endsParagraph: Bool = false) -> Mark {
        if endsParagraph { return .paragraph }
        guard let last = word.trimmingCharacters(in: .whitespaces).last else { return .unmarked }
        if ".!?…。！？".contains(last) { return .sentence }
        if ",;:—–、，；：".contains(last) { return .comma }
        return .unmarked
    }

    /// Seconds of pause kept (both sides together).
    static func kept(_ mark: Mark) -> TimeInterval {
        switch mark {
        case .unmarked: 0.15
        case .comma: 0.3
        case .sentence: 0.5
        case .paragraph: 0.75
        }
    }
}
