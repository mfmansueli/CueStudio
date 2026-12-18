//
//  CutFramePicking.swift
//  Cue Studio
//

import Foundation

/// Where an export cuts inside each pause cut out of a take (`PauseCutSlide`): the faces on both sides are read and the cut slides to
/// where they're most alike. A pause it can't read, or doesn't get to, keeps its cut: an export never fails for it.
nonisolated protocol CutFramePicking: Sendable {
    /// How far each pause cut of `edit` (as drawn for an export of the take at `take`) slides, by clip index, at `frameRate`. A cut
    /// picked before keeps its pick (`JoinAnswers`); of those not picked yet, at most `cap` are read (nil: all, the background's).
    func slides(for edit: TakeEdit, take: URL, frameRate: Double, cap: Int?) async -> [Int: TimeInterval]
}
