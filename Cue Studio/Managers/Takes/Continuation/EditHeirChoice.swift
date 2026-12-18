//
//  EditHeirChoice.swift
//  Cue Studio
//

import Foundation

/// Which take of a video in parts keeps its edit when the take holding it is deleted (`TakeLibraryService.remove(_:keepingEditFor:)`): a take
/// the edit already plays, in its order, so nothing new comes into the video; else the first part of the script, else a try. Only a take with
/// no edit and no draft of its own inherits, so nothing the creator made is written over.
nonisolated enum EditHeirChoice {
    /// - Parameters:
    ///   - holder: the take going.
    ///   - parts: its video (`TakeParts`); nothing inherits outside a video in parts.
    ///   - edit: the edit going on (the saved one, else the draft's).
    ///   - isFree: whether a take has no edit and no draft of its own.
    static func heir(of holder: UUID, in parts: TakeParts, playing edit: TakeEdit, isFree: (Take) -> Bool) -> Take? {
        guard parts.isInParts else { return nil }
        let partTakes = parts.parts.map(\.take)
        let candidates = (partTakes + parts.parts.flatMap(\.tries)).filter { $0.id != holder && isFree($0) }
        let played = edit.timeline.segments.compactMap { piece in
            piece.sourceID.flatMap { id in edit.sources.first { $0.id == id }?.takeID }
        }
        for id in played {
            if let take = candidates.first(where: { $0.id == id }) { return take }
        }
        return candidates.first
    }
}
