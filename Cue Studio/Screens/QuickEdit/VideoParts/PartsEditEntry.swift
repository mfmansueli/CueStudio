//
//  PartsEditEntry.swift
//  Cue Studio
//

import Foundation

/// Where Edit goes from a take (the one call for Edit, Edit video and Continue): a take alone opens as it always has; a video in parts opens
/// Before you edit the first time, and after that the take its edit is kept on (the edit open there, or saved there).
nonisolated enum PartsEditEntry {
    /// Not a video in parts: the editor on the take, as in 1.0.2.
    case alone(Take)
    /// Parts never put together: Before you edit.
    case beforeYouEdit(TakeParts)
    /// Parts already put together: the editor on the take that holds the edit.
    case together(Take)

    /// - Parameter hasDraft: whether an edit is open on a take (`QuickEditDraftStoring.hasDraft(for:)`).
    static func of(_ take: Take, parts: TakeParts, hasDraft: (UUID) -> Bool) -> PartsEditEntry {
        guard parts.isInParts else { return .alone(take) }
        let video = parts.parts.flatMap { [$0.take] + $0.tries } + parts.missing.flatMap(\.heldBy) + parts.unplaced
        // An edit open wins over one saved: it is what the creator left last.
        if let open = video.first(where: { hasDraft($0.id) }) ?? video.first(where: { $0.edit?.partsSeen != nil }) {
            return .together(open)
        }
        return .beforeYouEdit(parts)
    }

    var take: Take? {
        switch self {
        case .alone(let take), .together(let take): take
        case .beforeYouEdit: nil
        }
    }
}
