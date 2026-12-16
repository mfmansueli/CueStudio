//
//  UltraScriptServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Ultra AI's calls with a fake client: nothing goes out without permission or past the cap, a revoked permission or a Stop keeps the next call
/// from leaving, only the polished script comes back (a failed check or polish is a failure, never the draft), and every call is counted. With
/// the claim check (`UltraFlow.checked`) the polish works on the checked draft and keeps its corrections. What every request spent goes to the
/// ledger, failed ones included, with the fit that follows a script by itself as part of the script.
@MainActor
@Suite("Ultra AI script service")
struct UltraScriptServiceTests {
    private struct Scenario {
        let service: UltraScriptService
        let client: FakeUltraModelClient
        let consent: UltraConsentService
        let budget: UltraCallBudget
        let spend: UltraSpendLedger
        let defaults: TestDefaults
    }

    private func makeScenario(allowed: Bool = true, limit: Int = 30, available: Bool = true) -> Scenario {
        let defaults = TestDefaults()
        let consent = UltraConsentService(defaults: defaults.defaults)
        if allowed { consent.grant() }
        let budget = UltraCallBudget(defaults: defaults.defaults, limit: limit)
        let client = FakeUltraModelClient()
        let spend = UltraSpendLedger(defaults: defaults.defaults)
        let service = UltraScriptService(isAvailable: available, consent: consent, budget: budget, spend: spend) { client.made() }
        return Scenario(service: service, client: client, consent: consent, budget: budget, spend: spend, defaults: defaults)
    }

    private var request: ScriptRequest {
        var request = ScriptRequest(source: .prompt("Why I stopped buying bottled water"), platform: .tiktok, voice: nil, targetRange: 60...90)
        request.engine = .ultra
        return request
    }

    @Test func withoutPermissionNothingIsMadeOrSent() async {
        let scenario = makeScenario(allowed: false)
        defer { scenario.defaults.tearDown() }
        await #expect(throws: UltraError.consentRequired) { try await scenario.service.generate(request, reporting: nil) }
        #expect(scenario.client.requests.isEmpty && scenario.client.madeCount == 0 && scenario.budget.used == 0)
    }

    @Test func whereUltraIsntOfferedNothingIsMade() async {
        let scenario = makeScenario(available: false)
        defer { scenario.defaults.tearDown() }
        await #expect(throws: UltraError.notAvailable) { try await scenario.service.generate(request, reporting: nil) }
        #expect(scenario.client.madeCount == 0 && scenario.client.requests.isEmpty)
    }

    /// The app's flow: the draft, then its polish, which also corrects the claims (the study of 04/11/2026: a separate check didn't pay).
    @Test func theDraftThenItsPolishAndOnlyThePolishComesBack() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let run = try await scenario.service.run(request)
        #expect(run.flow == .polished && UltraFlow.standard == .polished)
        #expect(scenario.client.requests.map(\.stage) == [.draft, .review])
        #expect(scenario.client.requests[1].prompt.contains("A developed draft with a reason and an example."))
        #expect(run.script.text == "The polished script.")
        #expect(run.script.title == "Polished title")
        #expect(run.script.engine == .ultra && run.script.needsFactCheck)
        #expect(run.draft == "A developed draft with a reason and an example.")
        #expect(run.changes == ["Tightened the opening."])
        #expect(scenario.budget.used == 2)
    }

    /// A script from an idea keeps the title the creator picked on the card, whatever the editor wrote.
    @Test func aScriptFromAnIdeaKeepsTheIdeasTitle() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        var asked = request
        asked.brief = IdeaBrief(subject: "Why I stopped buying bottled water", angle: "", openingLine: "")
        #expect(try await scenario.service.generate(asked, reporting: nil).title == "Why I stopped buying bottled water")
        #expect(try await scenario.service.generate(request, reporting: nil).title == "Polished title")
    }

    @Test func revokedWhileTheDraftIsOutThePolishNeverLeaves() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.whileCalling = { stage in if stage == .draft { scenario.consent.revoke() } }
        await #expect(throws: UltraError.consentRevoked) { try await scenario.service.generate(request, reporting: nil) }
        #expect(scenario.client.requests.map(\.stage) == [.draft])
    }

    @Test func stoppedWhileTheDraftIsOutThePolishNeverLeaves() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let request = request
        let task = Task { try await scenario.service.generate(request, reporting: nil) }
        scenario.client.whileCalling = { stage in if stage == .draft { task.cancel() } }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(scenario.client.requests.map(\.stage) == [.draft])
    }

    @Test func aFailedPolishIsAFailureWithTheDraftKeptApart() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.review = .failure(UltraClientError(failure: .provider))
        do {
            _ = try await scenario.service.generate(request, reporting: nil)
            Issue.record("A failed polish returned a script")
        } catch let UltraError.reviewFailed(failure, draft) {
            #expect(failure == .provider && draft == "A developed draft with a reason and an example.")
        } catch {
            Issue.record("Unexpected error \(error)")
        }
        #expect(scenario.budget.used == 2)
    }

    @Test func aScriptIsCountedOnlyOnceWritten() async throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let consent = UltraConsentService(defaults: defaults.defaults)
        consent.grant()
        let client = FakeUltraModelClient()
        let allowance = UltraAllowanceService(defaults: defaults.defaults, membership: { .free })
        let service = UltraScriptService(client: client, consent: consent, budget: UltraCallBudget(defaults: defaults.defaults), allowance: allowance)
        _ = try await service.generate(request, reporting: nil)
        #expect(allowance.left == 2 && service.scriptsLeft == 2)
        client.review = .failure(UltraClientError(failure: .provider))
        _ = try? await service.generate(request, reporting: nil)
        #expect(allowance.left == 2)
    }

    @Test func withNoScriptsLeftNothingGoesOut() async {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let consent = UltraConsentService(defaults: defaults.defaults)
        consent.grant()
        let client = FakeUltraModelClient()
        let allowance = UltraAllowanceService(defaults: defaults.defaults, membership: { .free })
        allowance.setFreeLeft(0)
        let budget = UltraCallBudget(defaults: defaults.defaults)
        let service = UltraScriptService(client: client, consent: consent, budget: budget, allowance: allowance)
        await #expect(throws: UltraError.noScriptsLeft) { try await service.generate(request, reporting: nil) }
        #expect(client.requests.isEmpty && budget.used == 0)
    }

    @Test func aPolishThatIsntTheThreeKeysIsAFailure() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.review = .success(UltraModelReply(text: "Here is your script: The polished script.", finishedNormally: true))
        await #expect(throws: UltraError.reviewFailed(.incomplete, draft: "A developed draft with a reason and an example.")) {
            try await scenario.service.generate(request, reporting: nil)
        }
    }

    @Test func aDraftCutAtTheTokenCapIsNeverPolished() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.draft = .success(UltraModelReply(text: "A draft that stops mid", finishedNormally: false))
        await #expect(throws: UltraError.draftFailed(.incomplete)) { try await scenario.service.generate(request, reporting: nil) }
        #expect(scenario.client.requests.map(\.stage) == [.draft])
    }

    @Test func aFailedDraftIsCountedAndNothingFollows() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.draft = .failure(UltraClientError(failure: .unreachable))
        await #expect(throws: UltraError.draftFailed(.unreachable)) { try await scenario.service.generate(request, reporting: nil) }
        #expect(scenario.budget.used == 1 && scenario.client.requests.count == 1)
    }

    @Test func withoutRoomForBothCallsNoneGoesOut() async {
        let scenario = makeScenario(limit: 1)
        defer { scenario.defaults.tearDown() }
        await #expect(throws: UltraError.budgetExhausted) { try await scenario.service.generate(request, reporting: nil) }
        #expect(scenario.client.requests.isEmpty && scenario.budget.used == 0)
    }

    @Test func theRequestsLengthIsWhatTheDraftIsAsked() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        var automatic = request
        automatic.durationPolicy = .informative
        _ = try await scenario.service.run(automatic)
        #expect(scenario.client.requests[0].prompt.contains("Length: 60 to 90 seconds of speech"))
        automatic.platform = .youtube
        _ = try await scenario.service.run(automatic)
        #expect(scenario.client.requests.last { $0.stage == .draft }?.prompt.contains("Length: 60 to 90 seconds of speech") == true)
        _ = try await scenario.service.run(request, length: .required(60...90))
        #expect(scenario.client.requests.last { $0.stage == .draft }?.prompt.contains("the creator chose 60 to 90 seconds") == true)
    }

    // MARK: - The claim check

    @Test func theCheckedDraftIsWhatThePolishWorksOn() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let run = try await scenario.service.run(request, flow: .checked)
        #expect(scenario.client.requests.map(\.stage) == [.draft, .check, .review])
        #expect(scenario.client.requests[1].prompt.contains("Draft to check:\n\"\"\"\nA developed draft with a reason and an example."))
        let polish = scenario.client.requests[2].prompt
        #expect(polish.contains("Draft to polish:\n\"\"\"\nA checked draft with a reason and an example."))
        #expect(polish.contains("Corrected by the check:\n- A universal rule now says when it applies."))
        #expect(run.checked == "A checked draft with a reason and an example." && run.corrections.count == 1 && run.flow == .checked)
        #expect(run.script.text == "The polished script." && scenario.budget.used == 3)
    }

    @Test func withoutTheCheckThePolishIsToldNothingWasChecked() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        _ = try await scenario.service.run(request, flow: .polished)
        #expect(!scenario.client.requests[1].prompt.contains("already checked"))
    }

    @Test func aCheckWithNothingToCorrectStillHoldsThePolishToTheFacts() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.check = .success(UltraModelReply(text: #"{"script":"Same draft.","corrections":[]}"#, finishedNormally: true))
        _ = try await scenario.service.run(request, flow: .checked)
        let polish = scenario.client.requests[2].prompt
        #expect(polish.contains("add no new facts, numbers, studies or technical claims") && !polish.contains("Corrected by the check"))
    }

    @Test func aFailedCheckIsAFailureAndThePolishNeverLeaves() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.check = .success(UltraModelReply(text: #"{"script":"Checked.","corrections":[],"verdict":"ok"}"#, finishedNormally: true))
        do {
            _ = try await scenario.service.run(request, flow: .checked)
            Issue.record("A failed check returned a script")
        } catch let UltraError.reviewFailed(failure, draft) {
            #expect(failure == .incomplete && draft == "A developed draft with a reason and an example.")
        } catch {
            Issue.record("Unexpected error \(error)")
        }
        #expect(scenario.client.requests.map(\.stage) == [.draft, .check] && scenario.budget.used == 2)
    }

    @Test func revokedWhileTheCheckIsOutThePolishNeverLeaves() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.whileCalling = { stage in if stage == .check { scenario.consent.revoke() } }
        await #expect(throws: UltraError.consentRevoked) { try await scenario.service.run(request, flow: .checked) }
        #expect(scenario.client.requests.map(\.stage) == [.draft, .check])
    }

    @Test func withoutRoomForAllThreeCallsNoneGoesOut() async {
        let scenario = makeScenario(limit: 2)
        defer { scenario.defaults.tearDown() }
        await #expect(throws: UltraError.budgetExhausted) { try await scenario.service.run(request, flow: .checked) }
        #expect(scenario.client.requests.isEmpty && scenario.budget.used == 0)
    }

    @Test func theCheckIsReadStrictly() {
        #expect(UltraCheckReply(json: #"{"script":" A draft. ","corrections":["One."," "]}"#)?.corrections == ["One."])
        #expect(UltraCheckReply(json: #"{"script":"A draft.","corrections":[]}"#)?.script == "A draft.")
        #expect(UltraCheckReply(json: #"{"script":"","corrections":[]}"#) == nil)
        #expect(UltraCheckReply(json: #"{"script":"A draft."}"#) == nil)
        #expect(UltraCheckReply(json: #"{"script":"A draft.","corrections":[1]}"#) == nil)
        #expect(UltraCheckReply(json: "A draft.") == nil)
    }

    // MARK: - Fit to time

    /// 300 words, twice TikTok's 60–90 seconds.
    private var longScript: String { Array(repeating: "Light from the side shapes the face and the eyes.", count: 30).joined(separator: " ") }

    private func fitRequest(_ script: String) -> UltraFitRequest {
        UltraFitRequest(script: script, platform: .tiktok, range: 60...90)
    }

    @Test func aLongScriptIsFittedInOneCallWithItsRange() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let fitted = try await scenario.service.fit(fitRequest(longScript))
        #expect(fitted == "The fitted script.")
        #expect(scenario.client.requests.map(\.stage) == [.fit] && scenario.budget.used == 1)
        let prompt = scenario.client.requests[0].prompt
        #expect(prompt.contains("between 150 and 225 words") && prompt.contains("The script has 300 words now."))
        #expect(prompt.contains("Script to fit:\n\"\"\"\nLight from the side"))
    }

    /// On Auto a vertical video polished past its range (more than 15% over it) is fitted into it, one more call; a length the creator chose
    /// and YouTube's long form are left as they came.
    @Test func aPolishPastItsPlatformsRangeIsFittedOnce() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        // 330 words, no sentence said twice (a repeated one would be taken out as a loop).
        let long = (1...30).map { "Light from window number \($0) shapes the face and the eyes." }.joined(separator: " ")
        let reply = try JSONSerialization.data(withJSONObject: ["title": "Long", "script": long, "changes": [String]()])
        scenario.client.review = .success(UltraModelReply(text: try #require(String(bytes: reply, encoding: .utf8)), finishedNormally: true))
        var automatic = request
        automatic.durationPolicy = .informative
        let run = try await scenario.service.run(automatic)
        #expect(scenario.client.requests.map(\.stage) == [.draft, .review, .fit])
        #expect(run.script.text == "The fitted script.")
        #expect(scenario.budget.used == 3)
        let chosen = try await scenario.service.run(request)
        #expect(chosen.script.text == long && scenario.budget.used == 5)
        // YouTube's long form is written to the same range and fitted the same way (the owner's call, 04/11/2026).
        automatic.platform = .youtube
        let youTube = try await scenario.service.run(automatic)
        #expect(youTube.script.text == "The fitted script." && scenario.budget.used == 8)
    }

    /// A script in a regional variant keeps it through every call: the draft and the polish name it, the polish says its "you", and the fit
    /// that follows a polish past its range names it first (it named no language before); pt-BR's fit goes as it went.
    @Test func aVariantGoesThroughEveryCallToTheFit() async throws {
        let long = (1...40).map { "Light from window number \($0) shapes the face and the eyes." }.joined(separator: " ")
        let reply = try JSONSerialization.data(withJSONObject: ["title": "Long", "script": long, "changes": [String]()])
        for (language, variant, name) in [
            (CueLanguage.portuguesePortugal, nil, "Portuguese (Portugal)"), (.spanishMexico, nil, "Spanish (Mexico)"),
            (.english, "en_GB", "English (United Kingdom)"), (.portugueseBrazil, nil, nil),
        ] as [(CueLanguage, String?, String?)] {
            let scenario = makeScenario()
            defer { scenario.defaults.tearDown() }
            scenario.client.review = .success(UltraModelReply(text: try #require(String(bytes: reply, encoding: .utf8)), finishedNormally: true))
            var asked = request
            asked.language = language
            asked.languageVariant = variant.map { Locale(identifier: $0) }
            asked.durationPolicy = .informative
            let run = try await scenario.service.run(asked)
            #expect(run.script.text == "The fitted script.")
            let sent = scenario.client.requests
            #expect(sent.map(\.stage) == [.draft, .review, .fit])
            let written = "Write the script in \(name ?? language.englishName)."
            #expect(sent[0].prompt.hasPrefix(written) && sent[1].prompt.hasPrefix(written), "\(language)")
            #expect(sent[1].instructions.contains(language == .spanishMexico ? "never vosotros" : "tú or vosotros, never both"), "\(language)")
            if let name {
                #expect(sent[2].prompt.hasPrefix("Language: \(name); keep its spelling, vocabulary and form of address.\n"), "\(language)")
            } else {
                #expect(sent[2].prompt.hasPrefix("Platform: TikTok."), "\(language)")
            }
        }
    }

    @Test func aScriptAlreadyInTheRangeCostsNoCall() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let script = Array(repeating: "Light from the side shapes the face.", count: 25).joined(separator: " ")
        #expect(try await scenario.service.fit(fitRequest(script)) == script)
        #expect(scenario.client.requests.isEmpty && scenario.budget.used == 0)
    }

    @Test func withoutPermissionNothingIsFitted() async {
        let scenario = makeScenario(allowed: false)
        defer { scenario.defaults.tearDown() }
        await #expect(throws: UltraError.consentRequired) { try await scenario.service.fit(fitRequest(longScript)) }
        #expect(scenario.client.requests.isEmpty)
    }

    @Test func aFitThatIsntTheScriptAloneIsAFailure() async {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        scenario.client.fit = .success(UltraModelReply(text: #"{"script":"Short.","note":"cut the middle"}"#, finishedNormally: true))
        await #expect(throws: UltraError.fitFailed(.incomplete)) { try await scenario.service.fit(fitRequest(longScript)) }
        scenario.client.fit = .failure(UltraClientError(failure: .unreachable))
        await #expect(throws: UltraError.fitFailed(.unreachable)) { try await scenario.service.fit(fitRequest(longScript)) }
        #expect(scenario.budget.used == 2)
    }

    // MARK: - Cost

    /// Each stage's answer with Google's usage.
    private func meter(_ client: FakeUltraModelClient) throws {
        func metered(_ result: Result<UltraModelReply, any Error>, _ prompt: Int, _ output: Int, _ thinking: Int) throws
            -> Result<UltraModelReply, any Error> {
            var reply = try result.get()
            reply.promptTokens = prompt
            reply.outputTokens = output
            reply.thinkingTokens = thinking
            return .success(reply)
        }
        client.draft = try metered(client.draft, 1_000, 650, 1_600)
        client.check = try metered(client.check, 1_400, 500, 2_500)
        client.review = try metered(client.review, 1_465, 489, 2_053)
        client.fit = try metered(client.fit, 1_300, 300, 2_000)
    }

    @Test func aScriptRecordsWhatItsTwoCallsSpent() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try meter(scenario.client)
        let run = try await scenario.service.run(request)
        #expect(run.cost.calls == 2 && run.cost.meteredCalls == 2)
        #expect(run.cost.inputTokens == 2_465 && run.cost.outputTokens == 1_139 && run.cost.thinkingTokens == 3_653)
        #expect(scenario.spend.entries.map(\.kind) == [.script] && scenario.spend.entries[0].finished)
        #expect(scenario.spend.entries[0].cost == run.cost && scenario.spend.total == run.cost)
    }

    @Test func aScriptWithTheLabsCheckRecordsItsThreeCalls() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try meter(scenario.client)
        let run = try await scenario.service.run(request, flow: .checked)
        #expect(run.cost.calls == 3 && run.cost.meteredCalls == 3)
        #expect(run.cost.inputTokens == 3_865 && run.cost.outputTokens == 1_639 && run.cost.thinkingTokens == 6_153)
        #expect(scenario.spend.entries.map(\.kind) == [.script] && scenario.spend.entries[0].finished)
        #expect(scenario.spend.entries[0].cost == run.cost && scenario.spend.total == run.cost)
    }

    /// A failed polish spent the draft (and maybe part of itself): in the total, never as a finished script.
    @Test func aFailedScriptRecordsWhatWentOut() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try meter(scenario.client)
        scenario.client.review = .failure(UltraClientError(failure: .provider))
        _ = try? await scenario.service.generate(request, reporting: nil)
        let entry = try #require(scenario.spend.entries.first)
        #expect(entry.kind == .script && !entry.finished)
        #expect(entry.cost.calls == 2 && entry.cost.meteredCalls == 1 && entry.cost.inputTokens == 1_000)
        #expect(scenario.spend.summary(of: .script) == nil)
    }

    @Test func theFitThatFollowsAScriptByItselfIsPartOfIt() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try meter(scenario.client)
        let long = (1...30).map { "Light from window number \($0) shapes the face and the eyes." }.joined(separator: " ")
        let reply = try JSONSerialization.data(withJSONObject: ["title": "Long", "script": long, "changes": [String]()])
        scenario.client.review = .success(UltraModelReply(
            text: try #require(String(bytes: reply, encoding: .utf8)), finishedNormally: true, promptTokens: 1_465, outputTokens: 489,
            thinkingTokens: 2_053
        ))
        var automatic = request
        automatic.durationPolicy = .informative
        let run = try await scenario.service.run(automatic)
        #expect(scenario.client.requests.map(\.stage) == [.draft, .review, .fit])
        #expect(run.cost.calls == 3 && run.cost.inputTokens == 3_765)
        #expect(scenario.spend.entries.map(\.kind) == [.script] && scenario.spend.entries[0].cost == run.cost)
    }

    @Test func aFitTheCreatorAskedForIsItsOwnRecord() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        try meter(scenario.client)
        _ = try await scenario.service.fit(fitRequest(longScript))
        let entry = try #require(scenario.spend.entries.first)
        #expect(entry.kind == .fit && entry.finished && entry.cost.calls == 1 && entry.cost.thinkingTokens == 2_000)
        // In the range already, or not allowed: nothing went out, nothing is recorded.
        let script = Array(repeating: "Light from the side shapes the face.", count: 25).joined(separator: " ")
        _ = try await scenario.service.fit(fitRequest(script))
        scenario.consent.revoke()
        _ = try? await scenario.service.fit(fitRequest(longScript))
        #expect(scenario.spend.entries.count == 1)
    }

    /// Today's requests send no thinking setting (the model decides); a level picked for the comparison goes with every call of the script.
    @Test func theThinkingLevelGoesWithEveryCall() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        _ = try await scenario.service.run(request)
        #expect(scenario.client.requests.allSatisfy { $0.thinking == .model })
        scenario.service.thinking = .low
        _ = try await scenario.service.run(request)
        _ = try await scenario.service.fit(fitRequest(longScript))
        #expect(scenario.client.requests.suffix(3).map(\.thinking) == [.low, .low, .low])
    }

    @Test func onlyTheClaimCheckKeepsTheModelsOwnThinking() {
        let stages: [UltraStageRequest.Stage] = [.draft, .check, .review, .fit]
        #expect(stages.map { UltraThinking.lowExceptCheck.level(for: $0) } == [.low, nil, .low, .low])
        #expect(stages.allSatisfy { UltraThinking.model.level(for: $0) == nil && UltraThinking.medium.level(for: $0) == .medium })
    }

    @Test func theFitIsReadStrictly() {
        #expect(UltraFitReply(json: #"{"script":" Fitted. "}"#)?.script == "Fitted.")
        #expect(UltraFitReply(json: #"{"script":""}"#) == nil)
        #expect(UltraFitReply(json: #"{"script":"Fitted.","title":"x"}"#) == nil)
        #expect(UltraFitReply(json: "Fitted.") == nil)
    }

    // MARK: - Cue's server's count (DESIGN_PROJECT §57)

    @Test func eachScriptNamesTheInstallAndOneRunIDForAllItsCalls() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        let install = UUID()
        scenario.service.callerSource = UltraCallerSource(installID: { install }, proof: { "signed-pro" })
        _ = try await scenario.service.run(request)
        _ = try await scenario.service.run(request)
        let callers = scenario.client.requests.map(\.caller)
        #expect(callers.count == 4)
        #expect(callers.allSatisfy { $0.installID == install && $0.proof == "signed-pro" })
        #expect(callers[0].runID != nil && callers[0].runID == callers[1].runID)
        #expect(callers[2].runID == callers[3].runID && callers[2].runID != callers[0].runID)
    }

    @Test func withoutACallerSourceNothingAboutTheCreatorIsSent() async throws {
        let scenario = makeScenario()
        defer { scenario.defaults.tearDown() }
        _ = try await scenario.service.run(request)
        #expect(scenario.client.requests.allSatisfy { $0.caller == UltraCaller() })
    }

    @Test(arguments: [
        (UltraFailure.outOfScripts, UltraError.noScriptsLeft), (.paused, .paused), (.limited, .limited),
    ])
    func theServersRefusalsSayTheirOwnWordsAtAnyStage(failure: UltraFailure, error: UltraError) async {
        for stage in [UltraStageRequest.Stage.draft, .review] {
            let scenario = makeScenario()
            defer { scenario.defaults.tearDown() }
            if stage == .draft { scenario.client.draft = .failure(UltraClientError(failure: failure)) }
            if stage == .review { scenario.client.review = .failure(UltraClientError(failure: failure)) }
            await #expect(throws: error) { try await scenario.service.generate(request, reporting: nil) }
            #expect(!error.isWorthRetrying)
        }
    }

    private func meteredScenario(_ answer: UltraServerAllowance?) -> (Scenario, UltraAllowanceService) {
        let scenario = makeScenario()
        let allowance = UltraAllowanceService(defaults: scenario.defaults.defaults) { .free }
        let service = UltraScriptService(
            isAvailable: true, consent: scenario.consent, budget: scenario.budget, allowance: allowance, spend: scenario.spend
        ) { scenario.client.made() }
        service.callerSource = UltraCallerSource(installID: { UUID() }, proof: { nil })
        scenario.client.serverAllowance = answer
        return (Scenario(
            service: service, client: scenario.client, consent: scenario.consent, budget: scenario.budget, spend: scenario.spend,
            defaults: scenario.defaults
        ), allowance)
    }

    /// A polish the server finished but Cue never got (iOS took the connection while Cue was away) is counted there: the count on the dock's
    /// chip follows before the creator taps Try again, instead of showing one script more than there is.
    @Test func aPolishThatNeverArrivedAsksTheServerWhatIsLeft() async {
        func answer(left: Int) -> UltraServerAllowance {
            UltraServerAllowance(
                metering: "enforce", paused: false, membership: "free", freeLeft: left, monthLeft: 0, left: left, freeTotal: 3, monthTotal: 0
            )
        }
        let (scenario, allowance) = meteredScenario(answer(left: 3))
        defer { scenario.defaults.tearDown() }
        scenario.client.review = .failure(UltraClientError(failure: .incomplete))
        scenario.client.whileCalling = { stage in
            if stage == .review { scenario.client.serverAllowance = answer(left: 2) }
        }
        await #expect(throws: UltraError.self) { try await scenario.service.generate(request, reporting: nil) }
        await Wait.until { allowance.left == 2 }
    }

    @Test func whileTheServerEnforcesItsCountIsTheOneShownAndAsked() async {
        let usedUp = UltraServerAllowance(
            metering: "enforce", paused: false, membership: "free", freeLeft: 0, monthLeft: 0, left: 0, freeTotal: 3, monthTotal: 0
        )
        let (scenario, allowance) = meteredScenario(usedUp)
        defer { scenario.defaults.tearDown() }
        #expect(allowance.left == 3)
        await #expect(throws: UltraError.noScriptsLeft) { try await scenario.service.generate(request, reporting: nil) }
        #expect(allowance.left == 0 && scenario.service.scriptsLeft == 0)
        #expect(scenario.client.requests.isEmpty)
        #expect(scenario.client.allowanceCallers.first?.runID == nil)
    }

    @Test func whileTheServerOnlyObservesThisiPhonesCountShows() async throws {
        let observing = UltraServerAllowance(
            metering: "observe", paused: false, membership: "free", freeLeft: 0, monthLeft: 0, left: 0, freeTotal: 3, monthTotal: 0
        )
        let (scenario, allowance) = meteredScenario(observing)
        defer { scenario.defaults.tearDown() }
        _ = try await scenario.service.generate(request, reporting: nil)
        #expect(allowance.server == nil && allowance.left == 2)
    }

    @Test func anUnreachableCountLeavesThisiPhonesAndTheScriptIsWritten() async throws {
        let (scenario, allowance) = meteredScenario(nil)
        defer { scenario.defaults.tearDown() }
        _ = try await scenario.service.generate(request, reporting: nil)
        #expect(allowance.left == 2)
        #expect(scenario.client.requests.map(\.stage) == [.draft, .review])
    }

    @Test func withoutPermissionTheCountIsNeverAsked() async {
        let (scenario, _) = meteredScenario(nil)
        defer { scenario.defaults.tearDown() }
        scenario.consent.revoke()
        await scenario.service.refreshAllowance()
        #expect(scenario.client.madeCount == 0 && scenario.client.allowanceCallers.isEmpty)
    }
}
