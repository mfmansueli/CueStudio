//
//  FirstVoyageServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The first voyage's service: who sees it, what it keeps, one tip at a time (the next step's), ✕ for the session (Share's hides the
/// guide), the first draft's tip once, the steps done counted once (nothing said) and the first share ending it, the tips seen in place
/// not floating again, Share not floating once posting is left for later, hiding and bringing it back, what is measured, and "Delete my
/// Cue data".
@MainActor
@Suite("FirstVoyageService")
struct FirstVoyageServiceTests {
    private struct Scenario {
        let service: FirstVoyageService
        let library: ScriptLibraryService
        let takes: TakeLibraryService
        let milestones: MilestoneService
        let shareQueue: ShareQueueService
        let defaults: UserDefaults
    }

    private func makeScenario(
        scripts: [Script] = [], takes: [Take] = [], shares: Int = 0, defaults: UserDefaults? = nil, isEnabled: Bool = true
    ) -> Scenario {
        let defaults = defaults ?? UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: scripts))
        library.load()
        let takeLibrary = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        takeLibrary.load()
        let milestones = MilestoneService(defaults: defaults)
        for _ in 0..<shares { milestones.recordShare(of: UUID()) }
        let shareQueue = ShareQueueService(defaults: defaults)
        let service = FirstVoyageService(
            library: library, takes: takeLibrary, milestones: milestones, shareQueue: shareQueue, defaults: defaults, isEnabled: isEnabled
        )
        return Scenario(service: service, library: library, takes: takeLibrary, milestones: milestones, shareQueue: shareQueue, defaults: defaults)
    }

    /// A creator one step from the end: a script, its best take, Polish skipped. Share is next.
    private func makeScenarioAtShare(defaults: UserDefaults? = nil) -> (Scenario, Take) {
        let script = TestData.script()
        let take = TestData.take(scriptID: script.id, isBest: true)
        let scenario = makeScenario(scripts: [script], takes: [take], defaults: defaults)
        scenario.service.skipPolish(at: .editor)
        return (scenario, take)
    }

    @Test func aNewCreatorGetsTheGuideAndOneWhoSharedBeforeNever() {
        let fresh = makeScenario().service
        #expect(fresh.isActive)
        #expect(fresh.floatingStep == .write)
        let veteran = makeScenario(shares: 1).service
        #expect(!veteran.isActive)
        #expect(veteran.floatingStep == nil)
        #expect(veteran.marks.stage == .notNeeded)
        #expect(!veteran.canBeTurnedOn)
    }

    @Test func theStageIsDecidedOnceAndKept() {
        let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
        let first = makeScenario(defaults: defaults).service
        first.markPracticed()
        // Sharing later doesn't turn it into "not needed": the voyage says the first star is out there instead.
        let again = makeScenario(shares: 1, defaults: defaults).service
        #expect(again.marks.stage == .active)
        #expect(again.marks.practiced)
        #expect(again.progress.isComplete)
    }

    @Test func uiTestsWithoutTheArgumentNeverSeeItAndNothingIsSaved() {
        let scenario = makeScenario(isEnabled: false)
        #expect(scenario.service.floatingStep == nil)
        scenario.service.markPracticed()
        scenario.service.setOn(true)
        #expect(scenario.service.floatingStep == nil)
        #expect(scenario.defaults.data(forKey: DefaultsKey.firstVoyage) == nil)
    }

    @Test func onlyTheNextStepsTipShows() {
        let script = TestData.script()
        let service = makeScenario(scripts: [script]).service
        #expect(service.showsTip(for: .practice))
        #expect(service.floatingStep == .practice)
        #expect(!service.showsTip(for: .write) && !service.showsTip(for: .record) && !service.showsTip(for: .pick))
        service.markPracticed()
        #expect(service.floatingStep == .record)
        #expect(!service.showsTip(for: .practice))
    }

    @Test func closingATipPutsItAwayForTheSessionOnly() {
        let script = TestData.script()
        let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
        let today = makeScenario(scripts: [script], defaults: defaults).service
        today.closeTip(.practice, at: .page)
        #expect(!today.showsTip(for: .practice))
        #expect(today.floatingStep == nil, "nothing floats either")
        #expect(today.progress.current == .practice, "closing the tip doesn't do the step")
        // The next session, the step is still ahead: its tip is back.
        let tomorrow = makeScenario(scripts: [script], defaults: defaults).service
        #expect(tomorrow.showsTip(for: .practice))
    }

    @Test func skippingPolishMovesOnToSharing() {
        let script = TestData.script()
        let service = makeScenario(scripts: [script], takes: [TestData.take(scriptID: script.id, isBest: true)]).service
        #expect(service.showsTip(for: .polish))
        service.skipPolish(at: .editor)
        #expect(service.progress.current == .share)
        #expect(service.showsTip(for: .share))
        #expect(!service.showsTip(for: .polish))
    }

    @Test func captionsInTheEditorsDraftPolishBeforeDoneAndStayAfterTheAppIsClosed() {
        // The editor keeps its work in an autosaved draft; the take's own edit (what the steps read) only changes with Done.
        let script = TestData.script()
        let take = TestData.take(scriptID: script.id, isBest: true)
        let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
        let today = makeScenario(scripts: [script], takes: [take], defaults: defaults).service
        #expect(today.showsTip(for: .polish))
        today.markPolished()
        #expect(today.progress.current == .share)
        #expect(!today.showsTip(for: .polish))
        let relaunched = makeScenario(scripts: [script], takes: [take], defaults: defaults).service
        #expect(relaunched.progress.done.contains(.polish), "the take still has no edit: the mark is what keeps it done")
        #expect(relaunched.progress.current == .share)
        #expect(!relaunched.showsTip(for: .polish) && relaunched.floatingStep == .share)
    }

    @Test func skippingOrClosingPolishPutsItAwayForGood() {
        let script = TestData.script()
        let take = TestData.take(scriptID: script.id, isBest: true)
        let ways: [(FirstVoyageService) -> Void] = [{ $0.skipPolish(at: .editor) }, { $0.closeTip(.polish, at: .editor) }]
        for putsAway in ways {
            let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
            let today = makeScenario(scripts: [script], takes: [take], defaults: defaults).service
            putsAway(today)
            #expect(!today.showsTip(for: .polish))
            let relaunched = makeScenario(scripts: [script], takes: [take], defaults: defaults).service
            #expect(!relaunched.showsTip(for: .polish), "an optional step put away doesn't come back")
            #expect(relaunched.progress.current == .share)
            #expect(relaunched.showsTip(for: .share))
        }
    }

    @Test func closingTheShareTipHidesTheGuideUntilSettingsBringsItBack() {
        // A creator who isn't posting now had the last step float back every launch, with nothing after it to guide.
        for place in [VoyageTipPlace.scripts, .share] {
            let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
            let (today, take) = makeScenarioAtShare(defaults: defaults)
            #expect(today.service.floatingStep == .share)
            today.service.closeTip(.share, at: place)
            #expect(!today.service.isActive && today.service.floatingStep == nil)
            #expect(!today.service.showsTip(for: .share), "nor in Share to universe")
            let relaunched = makeScenario(scripts: today.library.scripts, takes: [take], defaults: defaults).service
            #expect(relaunched.floatingStep == nil, "it stays away after the app is closed")
            #expect(relaunched.canBeTurnedOn, "Settings › Personalize offers it again")
            relaunched.setOn(true)
            #expect(relaunched.floatingStep == .share)
        }
    }

    @Test func theFirstShareEndsAGuideHiddenByTheShareTipsClose() {
        // ✕ on Share hides the guide; the first video shared must still end it, or Settings › Personalize keeps offering a voyage that is over.
        let (scenario, take) = makeScenarioAtShare()
        var events: [VoyageTelemetryEvent] = []
        scenario.service.report = { events.append($0) }
        scenario.service.closeTip(.share, at: .share)
        #expect(!scenario.service.isActive)
        scenario.milestones.recordShare(of: take.id)
        scenario.service.noteStepsDone()
        #expect(scenario.service.marks.stage == .finished)
        #expect(!scenario.service.canBeTurnedOn, "Settings › Personalize says the voyage is finished")
        #expect(events.contains(.step(.share, .stepDone)), "the first share is measured")
    }

    @Test func aHiddenGuideCountsNoStepButTheFirstShare() {
        let (scenario, _) = makeScenarioAtShare()
        scenario.service.setOn(false)
        scenario.service.noteStepsDone()
        #expect(scenario.service.marks.stage == .hidden, "steps done before the share leave a hidden guide hidden")
        #expect(scenario.service.marks.announced.isEmpty)
    }

    @Test func closingAnEarlierTipStillHidesItForTheSessionOnly() {
        let (scenario, _) = makeScenarioAtShare()
        scenario.service.closeTip(.practice, at: .page)
        #expect(scenario.service.isActive && !scenario.service.isHidden, "only the last step's ✕ hides the guide")
    }

    @Test func undoBringsTheGuideHiddenByTheShareTipBackAsItWas() {
        for place in [VoyageTipPlace.scripts, .takes, .share] {
            let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
            let (today, take) = makeScenarioAtShare(defaults: defaults)
            today.service.noteStepsDone()
            let before = (marks: today.service.marks, done: today.service.progress.done)
            today.service.closeTip(.share, at: place)
            #expect(today.service.isHidden, "the place says the guide is hidden")
            #expect(today.service.undoHiding())
            #expect(today.service.marks == before.marks && today.service.progress.done == before.done)
            #expect(today.service.closedThisSession.isEmpty)
            #expect(today.service.showsTip(for: .share) && today.service.floatingStep == .share)
            #expect(!today.service.undoHiding(), "a second Undo has nothing to bring back")
            let relaunched = makeScenario(scripts: today.library.scripts, takes: [take], defaults: defaults).service
            #expect(relaunched.marks == before.marks && relaunched.floatingStep == .share, "the guide is back after a relaunch too")
        }
    }

    @Test func undoKeepsWhatTheSessionAlreadySaw() {
        let (scenario, _) = makeScenarioAtShare()
        scenario.service.tipShown(.share, at: .share)
        scenario.service.closeTip(.share, at: .share)
        #expect(scenario.service.undoHiding())
        #expect(scenario.service.showsTip(for: .share), "back in Share to universe")
        #expect(scenario.service.floatingStep == nil, "seen in its place: it doesn't float, as before the ✕")
    }

    @Test func undoAfterTheFirstShareOrADataEraseChangesNothing() {
        let (shared, take) = makeScenarioAtShare()
        shared.service.closeTip(.share, at: .share)
        shared.milestones.recordShare(of: take.id)
        shared.service.noteStepsDone()
        #expect(!shared.service.undoHiding())
        #expect(shared.service.marks.stage == .finished, "a voyage that ended never comes back")

        let (erased, _) = makeScenarioAtShare()
        erased.service.closeTip(.share, at: .scripts)
        erased.service.reset()
        let fresh = erased.service.marks
        #expect(!erased.service.undoHiding())
        #expect(erased.service.marks == fresh)
    }

    @Test func postingLeftForLaterDoesNotFloatButStillShowsWhereThePostHappens() {
        let (scenario, take) = makeScenarioAtShare()
        scenario.shareQueue.begin(takeID: take.id, operationID: UUID(), title: "Mornings", networks: [.tiktok, .reels])
        #expect(scenario.service.floatingStep == .share, "a queue still being posted isn't left for later")
        scenario.shareQueue.postLater(takeID: take.id, network: .tiktok)
        #expect(scenario.service.floatingStep == nil, "Post later: the queue's card and reminder bring it back")
        #expect(scenario.service.showsTip(for: .share), "Share to universe still shows it")
        #expect(scenario.service.isActive && scenario.service.progress.current == .share, "the step is still ahead until a post")
        scenario.shareQueue.discard(takeID: take.id)
        #expect(scenario.service.floatingStep == .share, "nothing planned any more: the tip floats again")
    }

    @Test func leavingTheWholeQueueForLaterStopsTheShareTipToo() {
        let (scenario, take) = makeScenarioAtShare()
        scenario.shareQueue.begin(takeID: take.id, operationID: UUID(), title: "Mornings", networks: [.tiktok])
        scenario.shareQueue.moveRestToLater(takeID: take.id)
        #expect(scenario.service.floatingStep == nil, "✕ on Continue posting leaves it for later")
    }

    @Test func theFirstDraftsTipShowsOnceForACueDraftBeforeTheFirstTake() {
        let script = TestData.script()
        let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
        let service = makeScenario(scripts: [script], defaults: defaults).service
        #expect(service.showsDraftTip(isCueDraft: true))
        #expect(!service.showsDraftTip(isCueDraft: false), "a script the creator wrote isn't Cue's draft")
        service.finishDraftTip(acted: true)
        #expect(!service.showsDraftTip(isCueDraft: true))
        #expect(!makeScenario(scripts: [script], defaults: defaults).service.showsDraftTip(isCueDraft: true), "it doesn't come back")
        let recorded = makeScenario(scripts: [script], takes: [TestData.take(scriptID: script.id)]).service
        #expect(!recorded.showsDraftTip(isCueDraft: true), "after the first take it's late for it")
    }

    @Test func eachStepDoneIsCountedOnceAndNothingIsSaid() {
        let script = TestData.script()
        let service = makeScenario(scripts: [script]).service
        #expect(service.stepsToAnnounce == [.write])
        service.noteStepsDone()
        #expect(service.stepsToAnnounce.isEmpty)
        service.markPracticed()
        #expect(service.stepsToAnnounce == [.practice])
        service.noteStepsDone()
        #expect(service.stepsToAnnounce.isEmpty && service.marks.announced == [.write, .practice])
    }

    @Test func theFirstShareEndsTheVoyage() {
        let scenario = makeScenario()
        scenario.milestones.recordShare(of: UUID())
        #expect(scenario.service.progress.current == nil)
        scenario.service.noteStepsDone()
        #expect(scenario.service.marks.stage == .finished)
        #expect(!scenario.service.canBeTurnedOn)
        scenario.service.setOn(true)
        #expect(!scenario.service.isActive)
    }

    @Test func aStepSeenInItsPlaceDoesNotFloatAgainThisSession() {
        let script = TestData.script()
        let defaults = UserDefaults(suiteName: "voyage-\(UUID().uuidString)")!
        let service = makeScenario(scripts: [script], defaults: defaults).service
        #expect(service.floatingStep == .practice)
        service.tipShown(.practice, at: .page)
        #expect(service.floatingStep == nil, "the page already said it")
        #expect(service.showsTip(for: .practice), "it still shows in its place")
        #expect(makeScenario(scripts: [script], defaults: defaults).service.floatingStep == .practice, "the next session it may float again")
    }

    @Test func aSingleTakeIsPickedByItselfAndTwoNeedTheCreator() {
        let script = TestData.script()
        let one = makeScenario(scripts: [script], takes: [TestData.take(scriptID: script.id)]).service
        #expect(one.progress.done.contains(.pick), "nothing to choose between")
        #expect(one.progress.current == .polish)
        let two = makeScenario(scripts: [script], takes: [TestData.take(scriptID: script.id), TestData.take(scriptID: script.id, number: 2)]).service
        #expect(two.progress.current == .pick)
        #expect(!VoyageStep.pick.tipMessage().contains("other"), "the tip never talks of takes that aren't there")
    }

    @Test func aVideoImportedFromPhotosIsNotAScriptAPracticeOrARecording() {
        var imported = TestData.take(scriptID: nil)
        imported.origin = .imported
        let service = makeScenario(takes: [imported]).service
        let done = service.progress.done
        #expect(!done.contains(.write) && !done.contains(.practice) && !done.contains(.record))
        #expect(service.progress.current == .write)
    }

    @Test func captionsAnExportMadeForItselfAreNotPickOrPolish() {
        let script = TestData.script()
        var take = TestData.take(scriptID: script.id)
        var edit = TakeEdit(sourceDuration: take.duration, aspect: take.aspect)
        edit.captions = [CaptionCue(text: "Hello", start: 0, end: 1)]
        take.edit = edit
        let first = TestData.take(scriptID: script.id, number: 2)
        let service = makeScenario(scripts: [script], takes: [take, first]).service
        #expect(!service.progress.done.contains(.pick), "an edit is not a pick")
        #expect(!service.progress.done.contains(.polish), "captions only cached by an export are shown off")
        edit.showsCaptions = true
        #expect(VoyageProgress.isPolished(edit), "turned on, they are the creator's polish")
    }

    /// The pauses Before you edit cut as the parts were put together aren't the creator's polish; one the creator cuts is.
    @Test func pausesCutAsThePartsWerePutTogetherAreNotPolish() throws {
        var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        var pause = CleanUpSuggestion(kind: .pause, span: TimeSpan(start: 10, end: 12), confidence: 0.9, status: .removed)
        pause.cutWhenOpened = true
        edit.suggestions = [pause]
        #expect(!VoyageProgress.isPolished(edit))
        let text = try #require(ExportFingerprint.text(of: edit))
        pause.cutWhenOpened = nil
        edit.suggestions = [pause]
        #expect(VoyageProgress.isPolished(edit))
        #expect(ExportFingerprint.text(of: edit) == text, "not part of the export's recipe")
    }

    @Test func hidingPutsItAwayUntilSettingsBringsItBackWithItsTips() {
        let service = makeScenario().service
        service.closeTip(.write, at: .scripts)
        service.setOn(false)
        #expect(service.floatingStep == nil)
        #expect(service.canBeTurnedOn)
        service.noteStepsDone()
        #expect(service.marks.announced.isEmpty, "a hidden guide counts nothing")
        service.setOn(true)
        #expect(service.floatingStep == .write, "turning it on brings the closed tip back too")
    }

    @Test func whatIsMeasuredIsTheStepThePlaceAndTheOutcomeAndShownCountsOnce() {
        let script = TestData.script()
        let service = makeScenario(scripts: [script]).service
        var events: [VoyageTelemetryEvent] = []
        service.report = { events.append($0) }
        service.tipShown(.practice, at: .page)
        service.tipShown(.practice, at: .page)
        service.tipShown(.practice, at: .scripts)
        service.tipActed(.practice, at: .scripts)
        service.closeTip(.practice, at: .page)
        service.draftTipShown()
        service.finishDraftTip(acted: false)
        #expect(events.map(\.parameters) == [
            ["tip": "practice", "place": "page", "outcome": "shown"],
            ["tip": "practice", "place": "scripts", "outcome": "shown"],
            ["tip": "practice", "place": "scripts", "outcome": "acted"],
            ["tip": "practice", "place": "page", "outcome": "closed"],
            ["tip": "draft", "place": "page", "outcome": "shown"],
            ["tip": "draft", "place": "page", "outcome": "closed"],
        ])
        events = []
        service.markPracticed()
        service.noteStepsDone()
        #expect(events.map(\.parameters) == [
            ["tip": "write", "outcome": "stepDone"], ["tip": "practice", "outcome": "stepDone"],
        ])
    }

    @Test func marksSavedByTheCardStillOpen() throws {
        // The first build of the voyage saved "closedTips" and "celebrated": the steps it lit stay said, the closed tips are forgotten.
        let json = #"{"stage":"active","practiced":true,"closedTips":[1],"celebrated":[0,1]}"#
        let marks = try JSONDecoder().decode(VoyageMarks.self, from: Data(json.utf8))
        #expect(marks.practiced)
        #expect(marks.announced == [.write, .practice])
        #expect(!marks.sawDraftTip)
        #expect(!marks.polished)
    }

    @Test func thePolishMarkIsKept() throws {
        var marks = VoyageMarks(stage: .active)
        marks.polished = true
        let decoded = try JSONDecoder().decode(VoyageMarks.self, from: JSONEncoder().encode(marks))
        #expect(decoded.polished)
    }

    @Test func deletingTheDataStartsTheVoyageOver() {
        let scenario = makeScenario()
        scenario.service.markPracticed()
        scenario.service.closeTip(.write, at: .scripts)
        scenario.service.setOn(false)
        scenario.service.reset()
        #expect(scenario.service.floatingStep == .write)
        #expect(!scenario.service.marks.practiced)
    }

    @Test func aPracticeIsFiveSecondsOfTextMovingOn() {
        #expect(!PracticeEvidence.counts(playedFor: 1, advanced: 200), "Play and Stop again")
        #expect(!PracticeEvidence.counts(playedFor: 30, advanced: 0), "the text never moved")
        #expect(PracticeEvidence.counts(playedFor: 5, advanced: 24))
    }
}
