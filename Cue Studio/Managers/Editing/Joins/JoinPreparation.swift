//
//  JoinPreparation.swift
//  Cue Studio
//

import AVFoundation
import Foundation

/// The export's cuts decided ahead of it, in the background while the creator edits (Quick edit, once an edit settles): where each
/// pause cut lands (`CutFramePicking`), then which of the cuts morph (`MorphCutMaking`), every answer kept (`JoinAnswers`). The
/// export then reads its answers and only draws; a cut still undecided is decided there, a few of them (`JoinChecks.exportCap`).
nonisolated enum JoinPreparation {
    /// Decides the cuts of `edit` of the take at `take` not decided yet, at the take's own frame rate (an export at another rate
    /// finds them within `JoinAnswers.tolerance`). Stops where it is when cancelled; what it decided stays.
    @concurrent
    static func prepare(_ edit: TakeEdit, take: URL, picker: (any CutFramePicking)?, morphs: (any MorphCutMaking)?) async {
        guard BetterJoins.isEnabled, picker != nil || morphs != nil,
              !PauseJoin.quietJoins(in: edit.timeline, suggestions: edit.suggestions).isEmpty else { return }
        let track = try? await AVURLAsset(url: take).loadTracks(withMediaType: .video).first
        let recorded = (try? await track?.load(.nominalFrameRate)) ?? 30
        let frameRate = max(24, Double(recorded).rounded())
        var drawn = edit
        if let picker {
            drawn = PauseCutSlide.applying(await picker.slides(for: edit, take: take, frameRate: frameRate, cap: nil), to: edit)
        }
        guard let morphs, !Task.isCancelled else { return }
        let plan = RenderPlan(drawn, purpose: .export(burnsInCaptions: false, shortSide: nil, frameRate: frameRate))
        await morphs.prepare(for: plan, take: take, frameRate: frameRate, shortSide: nil)
    }
}
