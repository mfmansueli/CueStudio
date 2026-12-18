//
//  JoinChecks.swift
//  Cue Studio
//

import Foundation

/// The order and number of cuts decided for an export (`JoinAnswers`): in the background, every one; at the export, only those
/// not decided yet, at most `exportCap`, the longest pauses first. A cut left undecided keeps the plain cut. Pure.
nonisolated enum JoinChecks {
    /// The most cuts an export decides itself, of each kind (the frame it lands on, whether it morphs): each costs about 0.25 to
    /// 0.3 s on a 15 Pro (`MorphCutExportDeviceTests`, 18/12/2026).
    static let exportCap = 4

    /// `joins` (indices of `edit.timeline.segments`, the clip after each cut), the one with the longest pause heard first: a long pause
    /// is where the face is most often still. Ties keep the edit's order.
    static func ordered(_ joins: [Int], in edit: TakeEdit) -> [Int] {
        joins.enumerated()
            .map { (offset: $0.offset, index: $0.element, pause: pauseLength(atJoin: $0.element, in: edit)) }
            .sorted { ($0.pause, -$0.offset) > ($1.pause, -$1.offset) }
            .map(\.index)
    }

    /// The pause heard at the cut before `segments[index]` (seconds); 0 when none was.
    static func pauseLength(atJoin index: Int, in edit: TakeEdit) -> TimeInterval {
        let segments = edit.timeline.segments
        guard index > 0, segments.indices.contains(index) else { return 0 }
        return PauseJoin.silence(between: segments[index - 1], and: segments[index], in: edit.suggestions)?.duration ?? 0
    }
}
