//
//  MorphCutMaking.swift
//  Cue Studio
//

import Foundation

/// Decides, when an export is written, which of its cuts morph (`MorphCutPlan` says which may; the picture says which can,
/// `MorphCutGate`) and gives the frames for them (`MorphFrames`). A cut it can't judge or make stays the plain cut: an export never
/// fails for a morph.
nonisolated protocol MorphCutMaking: Sendable {
    /// The morphed cuts of an export of `plan` (as drawn for it) of the take at `take`, at `frameRate` and `shortSide` (nil: the
    /// recordings' own); nil when none morphs.
    func morphs(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async -> MorphFrames?
}
