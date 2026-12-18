//
//  MorphCutChoice.swift
//  Cue Studio
//

import Foundation

/// Which cuts morph (`MorphCutPlan` says which may): those already judged to (`JoinAnswers`), and those `check` passes among those
/// not judged yet, the longest pause first (`JoinChecks`), at most `cap` (an export) or all of them (the background, nil). Every answer
/// is kept. A cut not judged keeps the plain cut.
nonisolated struct MorphCutChoice: Sendable {
    let answers: JoinAnswers
    let cap: Int?

    /// The joins of `candidates` that morph, in the order they play, at most `MorphCutPlan.limit`. `file` is each recording's file
    /// (nil: one that can't be read, never morphed); `check` judges one join's picture.
    func morphing(
        _ candidates: [MorphCutPlan.Join], in edit: TakeEdit, file: (UUID?) -> URL?, check: (MorphCutPlan.Join) async -> Bool
    ) async -> [MorphCutPlan.Join] {
        var approved: [MorphCutPlan.Join] = []
        var open: [(join: MorphCutPlan.Join, cut: JoinAnswers.Cut)] = []
        for join in candidates {
            guard let url = file(join.recording) else { continue }
            let cut = JoinAnswers.Cut(url, end: join.before, start: join.after)
            switch answers.morphs(at: cut) {
            case true?: approved.append(join)
            case false?: continue
            case nil: open.append((join, cut))
            }
        }
        let order = JoinChecks.ordered(open.map(\.join.index), in: edit)
        let checked = order.compactMap { index in open.first { $0.join.index == index } }.prefix(cap ?? MorphCutPlan.attempts)
        for entry in checked {
            guard !Task.isCancelled else { break }
            // An export stops judging once it has its morphs; the background judges every one, for whatever the export draws.
            if cap != nil, approved.count >= MorphCutPlan.limit { break }
            let passes = await check(entry.join)
            guard !Task.isCancelled else { break }
            answers.setMorphs(passes, at: entry.cut)
            if passes { approved.append(entry.join) }
        }
        return Array(approved.sorted { $0.index < $1.index }.prefix(MorphCutPlan.limit))
    }
}
