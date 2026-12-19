//
//  MorphCutChoiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Which cuts of an export morph (`MorphCutChoice`): those judged ahead of it, and of those not judged yet, at most the cap, the longest
/// pause first; every answer kept, and a cut not judged keeps the plain cut.
@Suite("MorphCutChoice")
struct MorphCutChoiceTests {
    private let take = URL(filePath: "/tmp/take-\(UUID().uuidString).mov")
    private let edit = ThreePauses.edit()

    private var candidates: [MorphCutPlan.Join] { MorphCutPlan.joins(in: edit, frameRate: 30) { _ in 1080 } }

    /// Judges with `verdict`, writing down the clips judged.
    private final class Judge: @unchecked Sendable {
        var judged: [Int] = []
        let verdict: (Int) -> Bool
        init(_ verdict: @escaping (Int) -> Bool = { _ in true }) { self.verdict = verdict }
    }

    private func choose(_ answers: JoinAnswers, cap: Int?, judge: Judge) async -> [Int] {
        await MorphCutChoice(answers: answers, cap: cap).morphing(candidates, in: edit, file: { _ in take }, check: { join in
            judge.judged.append(join.index)
            return judge.verdict(join.index)
        }).map(\.index)
    }

    @Test func everyPauseMayMorph() {
        #expect(candidates.map(\.index) == [1, 2, 3])
    }

    /// The export judges at most the cap, the longest pause first; the cut it doesn't judge keeps the plain cut.
    @Test func theExportJudgesAtMostTheCap() async {
        let judge = Judge()
        let morphing = await choose(JoinAnswers(), cap: 2, judge: judge)
        #expect(judge.judged == [2, 3])
        #expect(morphing == [2, 3], "clip 1's cut, not judged, stays plain")
        let none = Judge()
        #expect(await choose(JoinAnswers(), cap: 0, judge: none).isEmpty)
        #expect(none.judged.isEmpty)
    }

    /// Judged in the background, the export judges nothing: it reads the answers kept per cut.
    @Test func theAnswersAreKeptPerCut() async {
        let answers = JoinAnswers()
        let background = Judge { $0 != 3 }
        #expect(await choose(answers, cap: nil, judge: background) == [1, 2])
        #expect(background.judged == [2, 3, 1])
        let export = Judge()
        #expect(await choose(answers, cap: JoinChecks.exportCap, judge: export) == [1, 2])
        #expect(export.judged.isEmpty, "nothing judged twice")
    }

    /// A cut that moves after it was judged is judged again; the others keep their answers.
    @Test func aMovedCutIsJudgedAgain() async throws {
        let answers = JoinAnswers()
        _ = await choose(answers, cap: nil, judge: Judge())
        let moved = try #require(candidates.first { $0.index == 3 })
        // The cut at clip 3 now leaves off a little later in the take: its frames aren't the ones judged.
        let movedCandidates = candidates.map { join in
            join.index == 3
                ? MorphCutPlan.Join(index: 3, recording: nil, firstFrame: join.firstFrame, before: moved.before + 0.1, after: moved.after)
                : join
        }
        var judged: [Int] = []
        let choice = MorphCutChoice(answers: answers, cap: JoinChecks.exportCap)
        _ = await choice.morphing(movedCandidates, in: edit, file: { _ in take }, check: {
            judged.append($0.index)
            return true
        })
        #expect(judged == [3])
    }
}
