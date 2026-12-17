//
//  VoyageProgressTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The first voyage's steps, read from what the creator has: nothing is locked, a step done out of order counts, a single take is
/// picked by itself, only captions the creator turned on polish, and the first video shared completes the voyage.
@Suite("VoyageProgress")
struct VoyageProgressTests {
    private let marks = VoyageMarks(stage: .active)

    private let scriptID = UUID()

    private func take(best: Bool = false, edit: TakeEdit? = nil, number: Int = 1) -> Take {
        var take = TestData.take(scriptID: scriptID, number: number, isBest: best)
        take.edit = edit
        return take
    }

    /// A video recorded in parts has nothing to pick: its takes are pieces of it. Two whole takes still wait for a star.
    @Test func aVideoInPartsHasNothingToPick() {
        let script = ContinuationData.script()
        let parts = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
        ]
        #expect(VoyageProgress(scripts: 1, takes: parts, shares: 0, marks: marks).done.contains(.pick))
        let whole = [ContinuationData.take(1, of: script, until: nil), ContinuationData.take(2, of: script, until: nil)]
        let progress = VoyageProgress(scripts: 1, takes: whole, shares: 0, marks: marks)
        #expect(!progress.done.contains(.pick) && progress.current == .pick)
    }

    @Test func aNewCreatorStartsAtWriting() {
        let progress = VoyageProgress(scripts: 0, takes: [], shares: 0, marks: marks)
        #expect(progress.done.isEmpty)
        #expect(progress.current == .write)
        #expect(!progress.isComplete)
    }

    @Test func theFirstFlightLeavesWritingAndPracticeDone() {
        var practiced = marks
        practiced.practiced = true
        let progress = VoyageProgress(scripts: 1, takes: [], shares: 0, marks: practiced)
        #expect(progress.done == [.write, .practice])
        #expect(progress.current == .record)
        #expect(progress.done.count == 2)
    }

    @Test func recordingCountsAsPracticeSoSkippingItNeverLeavesTheStepBehind() {
        let progress = VoyageProgress(scripts: 1, takes: [take(), take(number: 2)], shares: 0, marks: marks)
        #expect(progress.done.isSuperset(of: [.write, .practice, .record]))
        #expect(progress.current == .pick)
    }

    @Test func aStepOnceDoneStaysDoneWhenASecondTakeComes() {
        var noted = marks
        noted.announced = [.write, .practice, .record, .pick]
        let progress = VoyageProgress(scripts: 1, takes: [take(), take(number: 2)], shares: 0, marks: noted)
        #expect(progress.done.contains(.pick), "the single take was picked by itself; a second one doesn't undo it")
        #expect(progress.current == .polish)
    }

    @Test func captionsMadeInTheEditorPolishBeforeDone() {
        var polished = marks
        polished.polished = true
        let takes = [take(best: true), take(number: 2)]
        #expect(VoyageProgress(scripts: 1, takes: takes, shares: 0, marks: marks).current == .polish)
        #expect(VoyageProgress(scripts: 1, takes: takes, shares: 0, marks: polished).current == .share)
    }

    @Test func aStarOrASingleTakePicksTheBestTakeButAnEditDoesNot() {
        #expect(VoyageProgress(scripts: 1, takes: [take(best: true), take(number: 2)], shares: 0, marks: marks).current == .polish)
        #expect(VoyageProgress(scripts: 1, takes: [take()], shares: 0, marks: marks).current == .polish, "nothing to choose between")
        let edited = [take(edit: TakeEdit(sourceDuration: 30, aspect: .portrait)), take(number: 2)]
        #expect(VoyageProgress(scripts: 1, takes: edited, shares: 0, marks: marks).current == .pick)
    }

    @Test func captionsACutPauseOrASkipPolishIt() {
        var captioned = TakeEdit(sourceDuration: 30, aspect: .portrait)
        captioned.captions = [CaptionCue(text: "Hello", start: 0, end: 1)]
        #expect(VoyageProgress(scripts: 1, takes: [take(best: true, edit: captioned)], shares: 0, marks: marks).current == .polish, "kept by an export")
        captioned.showsCaptions = true
        #expect(VoyageProgress(scripts: 1, takes: [take(best: true, edit: captioned)], shares: 0, marks: marks).current == .share)

        var cleaned = TakeEdit(sourceDuration: 30, aspect: .portrait)
        cleaned.suggestions = [CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 2, end: 3), confidence: 0.9, status: .removed)]
        #expect(VoyageProgress(scripts: 1, takes: [take(best: true, edit: cleaned)], shares: 0, marks: marks).current == .share)

        var kept = TakeEdit(sourceDuration: 30, aspect: .portrait)
        kept.suggestions = [CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 2, end: 3), confidence: 0.9, status: .kept)]
        #expect(VoyageProgress(scripts: 1, takes: [take(best: true, edit: kept)], shares: 0, marks: marks).current == .polish)

        var skipped = marks
        skipped.skippedPolish = true
        #expect(VoyageProgress(scripts: 1, takes: [take(best: true)], shares: 0, marks: skipped).current == .share)
    }

    @Test func theFirstShareCompletesTheVoyageWhateverWasSkipped() {
        let progress = VoyageProgress(scripts: 0, takes: [], shares: 1, marks: marks)
        #expect(progress.isComplete)
        #expect(progress.current == nil)
        #expect(progress.done.count == VoyageProgress.stepCount)
    }

    @Test func aStepDoneOutOfOrderCountsAndTheCardNamesTheFirstAhead() {
        // A freestyle take with no script: writing counts (there is something to post), and picking is next.
        let progress = VoyageProgress(scripts: 0, takes: [take(), take(number: 2)], shares: 0, marks: marks)
        #expect(progress.done.contains(.write))
        #expect(progress.current == .pick)
    }
}
