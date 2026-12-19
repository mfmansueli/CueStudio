//
//  BestTakeReasonTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Why Cue picks a take: only what the takes' lengths can tell.
@Suite("BestTakeReason")
struct BestTakeReasonTests {
    private func takes(_ durations: [TimeInterval]) -> [Take] {
        let script = UUID()
        return durations.enumerated().map { index, duration in
            var take = TestData.take(scriptID: script, number: index + 1)
            take.duration = duration
            return take
        }
    }

    @Test func aTakeInsideTheIdealRangeThatRunsTheScriptAndIsClosestSaysAllThree() {
        let all = takes([12, 58, 75])
        let reasons = BestTakeReason.reasons(for: all[1], among: all, expectedDuration: 55, idealRange: 30...60)
        #expect(reasons == [.fitsPlatform(duration: 58), .readWholeScript, .closestToScript])
    }

    @Test func aTakeThatStoppedEarlyIsNotSaidToHaveReadTheScript() {
        let all = takes([10, 55])
        let reasons = BestTakeReason.reasons(for: all[0], among: all, expectedDuration: 55, idealRange: 30...60)
        #expect(!reasons.contains(.readWholeScript) && !reasons.contains(.closestToScript))
    }

    @Test func outsideTheRangeThereIsNoFitReason() {
        let all = takes([40, 90])
        let reasons = BestTakeReason.reasons(for: all[1], among: all, expectedDuration: 80, idealRange: 30...60)
        #expect(!reasons.contains { if case .fitsPlatform = $0 { true } else { false } })
    }

    @Test func theProposalIsIdentifiedByItsPick() {
        let all = takes([30, 31])
        let proposal = BestTakeProposal(takes: all, best: all[1], reasons: [], platformLabel: "TikTok", ideal: 15...60)
        #expect(proposal.id == all[1].id)
    }

    /// Pick your best take says where the video really is: a shared video still compares its takes, and never reads TO PICK.
    @Test func theSubtitleFollowsTheVideosStage() {
        let all = takes([30, 31])
        let picking = BestTakeProposal(takes: all, best: all[1], reasons: [], platformLabel: "TikTok", ideal: 15...60)
        #expect(picking.subtitle == "TO PICK · 2 TAKES")
        let shared = BestTakeProposal(takes: all, best: all[1], reasons: [], platformLabel: "TikTok", ideal: 15...60, stage: .shared)
        #expect(shared.subtitle == "SHARED · 2 TAKES")
        var saved = shared
        let operation = ExportOperation(
            id: UUID(), takeID: all[1].id, fingerprint: "f", fileName: "f.mov", createdAt: TestData.now, countedAt: TestData.now,
            deliveries: [.photoLibrary(assetID: nil)]
        )
        var exported = all[1]
        exported.isExported = true
        saved.finish = TakeFinish(takes: [exported], facts: TakeFinishFacts(operations: [operation], records: []))
        #expect(saved.subtitle == "SAVED · 2 TAKES")
    }
}
