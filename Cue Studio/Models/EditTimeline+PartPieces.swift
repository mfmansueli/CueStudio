//
//  EditTimeline+PartPieces.swift
//  Cue Studio
//

import Foundation

nonisolated extension EditTimeline {
    /// Cuts what plays of the recording `source` (nil: the take) where one of its pieces ends and the next starts (`PartPieceTimes`),
    /// so a part recorded later can go between them: what lies between the two pieces goes, and where nothing does, the clip is split
    /// at the piece's end. A clip that doesn't reach across stays as it is. False, and no change, when nothing plays across.
    @discardableResult
    mutating func cutPieces(of source: UUID?, between first: TimeSpan, and second: TimeSpan) -> Bool {
        let gap = TimeSpan(start: first.end, end: max(first.end, second.start))
        if gap.duration > 0.001 { return remove([gap], in: source) }
        // Pieces that touch: a split where they meet, in every clip of the recording that plays across it.
        var changed = false
        while let index = segments.indices.first(where: { index in
            let segment = segments[index]
            return segment.sourceID == source && segment.sourceStart + Self.minimumDuration <= gap.start
                && gap.start <= segment.sourceEnd - Self.minimumDuration
        }) {
            let segment = segments[index]
            let edited = editedStart(ofSegmentAt: index) + segment.editedOffset(forSource: gap.start - segment.sourceStart)
            guard split(atEdited: edited) else { break }
            changed = true
        }
        return changed
    }
}
