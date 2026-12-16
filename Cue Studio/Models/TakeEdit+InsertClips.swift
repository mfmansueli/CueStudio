//
//  TakeEdit+InsertClips.swift
//  Cue Studio
//

import Foundation

nonisolated extension TakeEdit {
    /// Puts other recordings in as clips, each where its `index` says; several at the same place play in the order given. What already
    /// plays stays as it is, and what is laid on a clip stays on it. One too short to be a clip is left out and leaves nothing behind.
    /// - Returns: each one's clip, in the order given; nil for one left out.
    @discardableResult
    mutating func insertClips(_ insertions: [ClipInsertion]) -> [UUID?] {
        var next = self
        if !next.timeline.isArranged { next.anchorOverlays() }
        let count = timeline.segments.count
        var ids = [UUID?](repeating: nil, count: insertions.count)
        var added = 0
        // The order given settles those at the same place (`sorted` doesn't promise to).
        let inOrder = insertions.enumerated().sorted {
            ($0.element.index, $0.offset) < ($1.element.index, $1.offset)
        }
        for (offset, insertion) in inOrder {
            let source = insertion.source
            // On a copy: a recording refused must not stay in the timeline's list.
            var timeline = next.timeline
            let place = min(max(0, insertion.index), count) + added
            guard let id = timeline.insertClip(source: source.id, duration: source.duration, span: insertion.part, at: place) else { continue }
            next.timeline = timeline
            next.sources.append(source)
            next.setBackground(insertion.background, for: source.id)
            ids[offset] = id
            added += 1
        }
        if added > 0 { self = next }
        return ids
    }
}
