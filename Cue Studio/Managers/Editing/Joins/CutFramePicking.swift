//
//  CutFramePicking.swift
//  Cue Studio
//

import Foundation

/// Where an export cuts inside each pause cut out of a take (`PauseCutSlide`): the faces on both sides are read and the cut slides to
/// where they're most alike. A pause it can't read keeps its cut: an export never fails for it.
nonisolated protocol CutFramePicking: Sendable {
    /// How far each pause cut of `edit` (as drawn for an export of the take at `take`) slides, by clip index, at `frameRate`.
    func slides(for edit: TakeEdit, take: URL, frameRate: Double) async -> [Int: TimeInterval]
}
