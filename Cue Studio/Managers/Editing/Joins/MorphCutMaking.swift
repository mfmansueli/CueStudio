//
//  MorphCutMaking.swift
//  Cue Studio
//

import Foundation

/// Decides which cuts of an export morph, ahead of it where it can (`MorphCutPlan` says which may; the picture says which can,
/// `MorphCutGate`) and gives the frames for them (`MorphFrames`). A cut it can't judge or make stays the plain cut: an export never
/// fails for a morph.
nonisolated protocol MorphCutMaking: Sendable {
    /// The morphed cuts of an export of `plan` (as drawn for it) of the take at `take`, at `frameRate` and `shortSide` (nil: the
    /// recordings' own); nil when none morphs.
    func morphs(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async -> MorphFrames?

    /// Judges ahead of the export every cut of `plan` that may morph and wasn't judged yet, and keeps the answers (`JoinAnswers`), so the
    /// export only draws (`JoinPreparation`).
    func prepare(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async
}
