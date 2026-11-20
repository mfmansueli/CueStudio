//
//  ScriptAIService.swift
//  Cue Studio
//

import Foundation
import FoundationModels
import os

/// Writes scripts with Apple Intelligence and nothing else: the on-device model for rewrites, hooks
/// and ideas (fast, offline), Private Cloud Compute for free prompts (more knowledge), each covering
/// for the other (`AIModelRoute.fallback(after:)`). Scripts come back structured (`ScriptDraft`),
/// never as free text to parse. Without any model, formats still get their structured draft built
/// from the brief.
@MainActor
@Observable
final class ScriptAIService: ScriptWriting {
    /// Private Cloud Compute needs the managed `com.apple.developer.private-cloud-compute`
    /// entitlement in both `Cue Studio.entitlements` and the signed provisioning profile. Apple
    /// has approved access for the team. A test keeps this flag and the entitlements file in sync;
    /// device signing must also include it before making a cloud request, because the framework
    /// stops the app if it is missing even when `isAvailable` says yes.
    nonisolated static let hasPrivateCloudComputeEntitlement = true

    /// Settings › Privacy & AI data › Apple Intelligence (`PrivacyPreferencesService`).
    var isEnabled = true

    /// Nil while Private Cloud Compute is off.
    private let privateCloud: PrivateCloudComputeLanguageModel?
    private let capabilities: AIModelCapabilities
    private let planner: AIModelPlanner
    /// The model every task tries first, whatever `AIModelRoute.choose` would pick (the device measurements compare the two); nil follows it.
    private let preferredModel: AIModelRoute?
    /// Optional evaluation override. Production keeps the framework default until measured against real outputs.
    let cloudReasoning: ContextOptions.ReasoningLevel?
    #if DEBUG
    /// Isolated UI ablation; normal Debug launches and Release retain the request's own policy.
    var uiTestDurationPolicy: ScriptDurationPolicy?
    /// Evaluation only: planning has not demonstrated a consistent editorial gain.
    var evaluatesCloudPlanning = false
    var evaluatesEditorialReview = false
    var evaluatesFreeProse = false
    var evaluatesDeliveryOnlyVoice = false
    var editorialMethodOverride: Bool?
    #endif
    var usesEditorialMethod: Bool {
        #if DEBUG
        editorialMethodOverride ?? PCCEditorialExamples.isEnabled
        #else
        PCCEditorialExamples.isEnabled
        #endif
    }
    /// The on-device model's own count of a request, for fitting it to the window (`ContextBudget`).
    let measure: PromptMeasuring
    private let logger = Logger(subsystem: "studio.cue", category: "ScriptAI")
    private var foregroundRequests = 0
    private var backgroundWork: [UUID: Task<String?, Never>] = [:]
    /// Actual route of the last successful idea batch, for device quality measurements.
    private(set) var lastIdeaModel: AIModelRoute?
    /// Whether Private Cloud Compute edited the last batch (`IdeaEdits`), and the batch as the model wrote it before, in the slots' order, for
    /// the same measurements.
    private(set) var lastIdeasEdited = false
    private(set) var lastIdeaDrafts: [IdeaBriefReader.Answer] = []
    /// Ideas being written (`suggestIdeas`): cancelled when the creator asks for something that is not ideas.
    private var ideaWork: [UUID: Task<[ThemeIdea], any Error>] = [:]

    /// - Parameter capabilities: what the models can do and in which languages; Apple's own answers
    ///   unless a test gives a fixed list.
    init(
        usesPrivateCloudCompute: Bool = ScriptAIService.hasPrivateCloudComputeEntitlement, capabilities: AIModelCapabilities? = nil,
        measure: PromptMeasuring = OnDeviceMeasure(), preferredModel: AIModelRoute? = nil, cloudReasoning: ContextOptions.ReasoningLevel? = nil
    ) {
        privateCloud = usesPrivateCloudCompute ? PrivateCloudComputeLanguageModel() : nil
        self.measure = measure
        self.preferredModel = preferredModel
        self.cloudReasoning = cloudReasoning
        let capabilities = capabilities ?? AppleAIModelCapabilities(usesPrivateCloudCompute: usesPrivateCloudCompute)
        self.capabilities = capabilities
        planner = AIModelPlanner(capabilities: capabilities)
    }

    /// Private Cloud Compute counts as available only while this person's quota has room, so a
    /// used-up quota sends prompts to the device without a request that is bound to fail. Whether a
    /// model is available says nothing about a language: that is `writingFailure(in:)`.
    var availability: AIAvailability {
        let onDevice = capabilities.deviceStatus == .available
        let cloud = capabilities.cloudStatus == .available
        return AIAvailability(onDevice: onDevice, privateCloud: cloud, reason: onDevice || cloud ? nil : capabilities.deviceStatus.reason)
    }

    /// Why Apple Intelligence can't write in `languages` right now, told before anything is sent;
    /// nil when it can.
    func writingFailure(in languages: [Locale.Language]) -> AIPlanFailure? {
        planner.quickFailure(languages: languages.map(Self.locale(for:)))
    }

    // MARK: - Scripts

    func generate(_ request: ScriptRequest) async throws -> GeneratedScript {
        try await generate(request, reporting: nil)
    }

    func generate(_ request: ScriptRequest, reporting meter: WritingProgressMeter?) async throws -> GeneratedScript {
        #if DEBUG
        var request = request
        if let uiTestDurationPolicy { request.durationPolicy = uiTestDurationPolicy }
        #endif
        beginForeground()
        defer { endForeground() }
        let begin = ContinuousClock.now
        let task: AIModelRoute.Task = .freePrompt
        guard isEnabled else { throw ScriptAIError.modelUnavailable(AIAvailability.turnedOffReason) }
        let languages = request.language.map { [$0.locale] } ?? []
        let language = languages.first?.identifier
        let plan: AIPlan
        let planned = await planner.plan(task, languages: languages, checksFallback: false)
        try Task.checkCancellation()
        switch planned {
        case .success(let planned):
            plan = planned
        case .failure(let failure):
            AIFailureReport.note(failure, operation: "script", route: nil, language: language, seconds: 0, isFinal: true)
            throw failure.error()
        }
        // A request near the edge of the window leaves out what is optional of the voice first (`ContextBudget`).
        // A short request that still ran out of room (the model went on and on) is worth one more try on the
        // same model: the instructions and the idea are nowhere near the model's context, so "too long" can't
        // be the creator's doing, and a second run seldom does the same.
        let inputSize = ScriptPromptBuilder.instructions(for: request).count + ScriptPromptBuilder.prompt(for: request).count
        return try await withFallback(plan, retriesRunaway: inputSize < Self.smallInput, operation: "script", language: language) { model in
            let candidate = model == .onDevice ? self.resolvingVariant(of: request) : request
            let fitted = await self.fitted(candidate, on: model)
            return try await self.writeChecked(fitted, on: model, since: begin, language: language, meter: meter)
        }
    }

    /// One script on one model, kept to what the creator asked (`VoiceCheckedWriting`).
    private func writeChecked(
        _ request: ScriptRequest, on model: AIModelRoute, since begin: ContinuousClock.Instant, language: String?, meter: WritingProgressMeter?
    ) async throws -> GeneratedScript {
        #if DEBUG
        let request = editorialEvaluationRequest(request, on: model)
        #endif
        var maximum = model == .privateCloud ? AIRequestPolicy.cloudScriptAttempts : .max
        #if DEBUG
        if model == .privateCloud, evaluatesCloudPlanning { maximum = 3 }
        #endif
        let budget = AIGenerationBudget(maximum: maximum)
        let writing = VoiceCheckedWriting(
            draft: { request, violations in
                try await self.draftRepeatingLanguageOrEmpty(
                    request, on: model, since: begin, language: language, correcting: violations, meter: meter, budget: budget
                )
            },
            isGuardrailRefusal: Self.isGuardrailRefusal,
            report: { error, operation in
                AIFailureReport.note(error, operation: operation, route: model, language: language, seconds: 0, isFinal: false)
            }
        )
        var script = await expandingIfShort(try await writing.write(request), for: request, on: model, language: language, meter: meter)
        // A script that is still a sliver of what was asked (the model wrote six words, or stopped after one block) is a failed sample, not a short one:
        // lengthening a block of a few words doesn't fix it, a fresh draft often does. One more, and the longer of the two is kept.
        let minimum = ReadTime.words(for: request.targetRange.lowerBound, language: request.language)
        if request.durationPolicy == .targeted, model == .onDevice, script.usedLanguageModel, Self.expandsShortScripts,
           Double(ScriptExpansion.words(in: script.text)) < Double(minimum) * Self.sliver {
            AIFailureReport.note(
                ScriptAIError.emptyResponse, operation: "script.sliver", route: model, language: language, seconds: 0, isFinal: false
            )
            if let again = try? await writing.write(request) {
                let second = await expandingIfShort(again, for: request, on: model, language: language, meter: meter)
                if ScriptExpansion.words(in: second.text) > ScriptExpansion.words(in: script.text) { script = second }
            }
        }
        #if DEBUG
        if evaluatesEditorialReview, model == .privateCloud, request.durationPolicy == .informative,
           !script.isConciseStatement, script.voiceUse != .catalogOnly, budget.remaining > 0 {
            script = try await reviewingCloudDraft(script, request: request, budget: budget, checker: writing)
        }
        #endif
        // Where it stops moving forward is counted, never repaired: written again on its own, the one faulty block of the device run came back
        // with "Depois," in front of every vague sentence until the count was kept, and the script was worse (`ScriptProgressionCheck`).
        if script.usedLanguageModel {
            script.progressionDefects = ScriptProgressionCheck.defects(
                in: script.text, idea: ScriptProgressionCheck.promiseSource(of: request), language: request.language?.locale.language.languageCode?.identifier
            ).map(\.kind)
        }
        return script
    }

    /// A script with fewer words than this share of its minimum, after it was lengthened, is written once more from the start.
    static let sliver = 0.4

    /// The script, with the one more try of what measured on an iPhone to fix itself: a Japanese idea with an English catchphrase came back
    /// in English (told plainly the second time; if it still isn't in the language, the creator is told and nothing is saved), and now and
    /// then a request comes back with nothing in it and the same one works at once.
    private func draftRepeatingLanguageOrEmpty(
        _ request: ScriptRequest, on model: AIModelRoute, since begin: ContinuousClock.Instant, language: String?,
        correcting violations: [VoiceViolation] = [], meter: WritingProgressMeter?, budget: AIGenerationBudget
    ) async throws -> GeneratedScript {
        let attempt = ContinuousClock.now
        do {
            return try await draft(request, on: model, since: begin, correcting: violations, meter: meter, budget: budget)
        } catch ScriptAIError.wrongLanguage {
            AIFailureReport.note(
                ScriptAIError.wrongLanguage, operation: "script", route: model, language: language,
                seconds: attempt.duration(to: .now).inSeconds, isFinal: false
            )
            return try await draft(request, on: model, since: begin, insistsOnLanguage: true, correcting: violations, meter: meter, budget: budget)
        } catch ScriptAIError.emptyResponse {
            AIFailureReport.note(
                ScriptAIError.emptyResponse, operation: "script", route: model, language: language,
                seconds: attempt.duration(to: .now).inSeconds, isFinal: false
            )
            return try await draft(request, on: model, since: begin, correcting: violations, meter: meter, budget: budget)
        } catch ScriptAIError.timedOut where model == .onDevice {
            // Measured on an iPhone 15 Pro: a request that went quiet. One more, from the start; if it goes quiet too, the creator is told.
            AIFailureReport.note(
                ScriptAIError.timedOut, operation: "script", route: model, language: language,
                seconds: attempt.duration(to: .now).inSeconds, isFinal: false
            )
            return try await draft(request, on: model, since: begin, correcting: violations, meter: meter, budget: budget)
        }
    }

    /// The framework refused the request itself (not the answer): worth asking again without the creator's own words.
    private static func isGuardrailRefusal(_ error: any Error) -> Bool {
        if case LanguageModelError.guardrailViolation = error { return true }
        return false
    }

    private func resolvingVariant(of request: ScriptRequest) -> ScriptRequest {
        guard let variant = request.languageVariant, !capabilities.deviceSupports(variant) else { return request }
        var resolved = request
        resolved.languageVariant = nil
        return resolved
    }

    /// The limits a request to the model lives by (`GenerationDeadlines`); tests shorten them.
    static var deadlines = GenerationDeadlines.standard

    /// Writes the draft, and gives up on it when the model goes quiet (`ScriptAIError.timedOut`): a request that never answered kept the star on screen
    /// for ever. What had arrived by then is used when it is a script.
    private func draft(
        _ request: ScriptRequest, on model: AIModelRoute, since begin: ContinuousClock.Instant, insistsOnLanguage: Bool = false,
        correcting violations: [VoiceViolation] = [], meter: WritingProgressMeter?, budget: AIGenerationBudget
    ) async throws -> GeneratedScript {
        try budget.consume()
        let progress = GenerationProgress()
        let deadlines = model == .privateCloud
            ? GenerationDeadlines(firstResponse: .seconds(60), betweenResponses: .seconds(30), overall: .seconds(150))
            : Self.deadlines
        let work = Task {
            try await self.streamDraft(
                request, on: model, since: begin, insistsOnLanguage: insistsOnLanguage, correcting: violations,
                attempt: ScriptDraftAttempt(progress: progress, meter: meter, budget: budget)
            )
        }
        let watchdog = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                if progress.checkStalled(against: deadlines) {
                    work.cancel()
                    return
                }
            }
        }
        defer { watchdog.cancel() }
        do {
            return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
        } catch {
            // Cancelled by the watchdog, not by the creator: the model went quiet.
            if progress.didStall, !Task.isCancelled { throw ScriptAIError.timedOut }
            throw error
        }
    }

    /// Streams the draft so the time to the first words can be told apart from the time to the last.
    /// `begin` is when `generate` was called: choosing the model and building the request count as
    /// preparation, up to the moment the request goes out.
    private func streamDraft(
        _ request: ScriptRequest, on model: AIModelRoute, since begin: ContinuousClock.Instant, insistsOnLanguage: Bool,
        correcting violations: [VoiceViolation], attempt: ScriptDraftAttempt
    ) async throws -> GeneratedScript {
        let progress = attempt.progress
        let meter = attempt.meter
        if model == .privateCloud {
            return try await streamDevelopedCloudDraft(
                request, since: begin, insistsOnLanguage: insistsOnLanguage, correcting: violations, attempt: attempt
            )
        }
        let clock = ContinuousClock()
        let session = session(on: model, instructions: ScriptPromptBuilder.instructions(for: request, insistsOnLanguage: insistsOnLanguage))
        var prompt = ScriptPromptBuilder.prompt(for: request)
        if !violations.isEmpty { prompt += "\n" + ScriptPromptBuilder.correctionNote(for: violations) }
        let started = clock.now
        var firstResponse: Duration?
        var latest: GeneratedContent?
        var partial: ScriptDraft.PartiallyGenerated?
        // A bound on the answer: measured on an iPhone, a script the model kept on writing past its end ran 60 s and more
        // before "context size exceeded". The bound is generous (three tokens a word and room for the structure).
        let options = GenerationOptions(maximumResponseTokens: Self.responseTokens(for: request, on: model))
        var rescued: ScriptDraft?
        meter?.record(.drafting)
        var counted: ContinuousClock.Instant?
        do {
            let context = ContextOptions(includeSchemaInPrompt: true, reasoningLevel: model == .privateCloud ? cloudReasoning : nil)
            for try await snapshot in session.streamResponse(to: prompt, generating: ScriptDraft.self, options: options, contextOptions: context) {
                if firstResponse == nil { firstResponse = started.duration(to: clock.now) }
                progress.noteProgress()
                latest = snapshot.rawContent
                // Never shown: the page replays the finished, cleaned script.
                partial = snapshot.content
                // The words are counted a few times a second, not at every token: counting Japanese or Chinese runs a tokenizer.
                if let meter, counted.map({ $0.duration(to: clock.now) >= Self.countInterval }) ?? true {
                    counted = clock.now
                    meter.record(.wrote(words: Self.words(in: snapshot.content)))
                }
            }
        } catch {
            // A model that ran on past the end of a script it had already written, or went quiet before the end: what arrived is the script.
            guard AIFailure(error) == .tooLong || progress.didStall, let draft = Self.rescued(partial, request: request) else { throw error }
            logger.notice("The model stopped before the end of the script; using what had arrived")
            rescued = draft
        }
        // The watchdog's own cancellation is not the creator's.
        if !progress.didStall { try Task.checkCancellation() }
        let draft: ScriptDraft
        if let rescued {
            draft = rescued
        } else {
            guard let latest else {
                Self.noteEmpty("no snapshot arrived (first response \(firstResponse.map { "\($0)" } ?? "never"))")
                throw ScriptAIError.emptyResponse
            }
            if let complete = try? ScriptDraft(latest) {
                draft = complete
            } else if let cut = Self.rescued(partial, request: request) {
                // The bound ended it before the last field: the blocks that arrived are the script.
                draft = cut
            } else {
                let blocks = partial?.blocks?.count ?? 0
                let words = partial.map(Self.words(in:)) ?? 0
                // Only the shape of the answer, never its words: what each block is called and how long it is, whether the title and the last field came.
                let shape = (partial?.blocks ?? []).map { "\($0.label ?? "?"):\(ReadTime.wordCount(in: $0.text ?? ""))" }.joined(separator: ",")
                let title = partial?.title.map { "\(ReadTime.wordCount(in: $0))w" } ?? "missing"
                let fields = "title \(title), statesFacts \(partial?.statesFacts == nil ? "missing" : "set")"
                Self.noteEmpty(
                    "the answer was not a script: \(blocks) blocks, \(words) words, cap \(Self.responseTokens(for: request, on: model)) tokens; [\(shape)]; \(fields)"
                )
                throw ScriptAIError.emptyResponse
            }
        }
        let timings = GenerationTimings(
            prepare: begin.duration(to: started), firstResponse: firstResponse, generation: started.duration(to: clock.now)
        )
        return try finishedDraft(draft, request: request, model: model, timings: timings)
    }

    func finishedDraft(_ draft: ScriptDraft, request: ScriptRequest, model: AIModelRoute, timings: GenerationTimings) throws -> GeneratedScript {
        let language = request.language?.locale.language
        let spoken = model == .privateCloud ? ScriptVerbatimSlots(phrases: request.requiredPhrases).restoring(in: draft.scriptText) : draft.scriptText
        let protected = ScriptVerbatimProtection(spoken, phrases: request.requiredPhrases)
        let text = protected.restoring(in: ScriptPromptBuilder.collapsingRepeatedSentences(
            ScriptPromptBuilder.clean(protected.text, language: language, preserving: request.preservedPhrases)
        ))
        guard !text.isEmpty else {
            Self.noteEmpty("the script was empty once cleaned: \(draft.blocks.count) blocks")
            throw ScriptAIError.emptyResponse
        }
        try Self.requireLanguage(request.language?.locale.language, in: text)
        let title = request.ideaTitle ?? ScriptPromptBuilder.cleanTitle(draft.title, language: language, preserving: request.preservedPhrases)
        return GeneratedScript(
            title: title,
            text: text,
            usedLanguageModel: true,
            needsFactCheck: ScriptFactCheckPolicy.needsReview(for: request, on: model, statesFacts: draft.statesFacts),
            model: model,
            timings: timings
        )
    }

    // MARK: - Editing

    func rewrite(_ text: String, with tool: ScriptTool, context: RewriteContext) async throws -> String {
        try await rewriteReported(text, with: tool, context: context).text
    }

    /// The tool at work, a part of the script at a time and each part held to the tool's promise (`RewriteRunner`), with a report of what was done.
    func rewriteReported(_ text: String, with tool: ScriptTool, context: RewriteContext) async throws -> RewriteResult {
        beginForeground()
        defer { endForeground() }
        // The language the result must be in: the target of a translation, otherwise the script's own.
        let expected: Locale.Language?
        var needed: [Locale.Language] = []
        var pair: (source: String, target: String)?
        if tool == .translate {
            // A translation needs both languages, and never picks the target itself.
            guard let target = context.language else { throw ScriptAIError.unsupportedLanguage }
            expected = target.locale.language
            needed = [target.locale.language] + (context.sourceLanguage.map { [$0] } ?? [])
            pair = context.sourceLanguage.map { (Self.name(of: $0), target.localizedName) }
        } else {
            expected = context.sourceLanguage
            needed = context.sourceLanguage.map { [$0] } ?? []
        }
        let plan = try await plan(for: .rewrite, languages: needed, translation: pair)
        let operation = "rewrite.\(tool)"
        let language = expected?.minimalIdentifier
        let voice = tool == .inMyVoice ? context.voice : nil
        let ask: RewriteRunner.Ask = { [self] part, details in
            @MainActor func attempt(on model: AIModelRoute) async throws -> String {
                let instructions = ScriptPromptBuilder.rewriteInstructions(
                    voice: voice, rules: context.rules, register: PlatformRegister(context.platform),
                    language: expected, translatingTo: tool == .translate ? context.language?.englishName : nil, brand: context.brand
                )
                let session = self.session(on: model, instructions: instructions, transformsText: true)
                let prompt = ScriptPromptBuilder.rewritePrompt(for: part, tool: tool, context: context, part: details, on: model)
                // A bound on what a part may answer: a part that goes on and on (measured on an iPhone 15 Pro, a script lengthened for YouTube) ran into the
                // model's window and took the whole tool down with "too long". Cut at its bound it is a part that missed, and is asked again or left as it was.
                let options = GenerationOptions(maximumResponseTokens: Self.rewriteTokens(for: part, details: details))
                let answer = try await self.answering { try await session.respond(to: prompt, options: options).content }
                let response = ScriptPromptBuilder.withoutEchoedInstructions(answer, prompt: prompt, source: part)
                // The creator's own sentences the model kept as they were keep their dashes; what it wrote has none.
                let preserved = ScriptPromptBuilder.preserved(inRewriteOf: part, tool: tool, voice: context.voice, brand: context.brand)
                let rewritten = ScriptPromptBuilder.clean(response, language: expected, preserving: preserved, source: part)
                guard !rewritten.isEmpty else { throw ScriptAIError.emptyResponse }
                try Self.requireLanguage(expected, in: rewritten)
                return rewritten
            }
            return try await self.withFallback(plan, operation: operation, language: language) { model in
                do {
                    return try await attempt(on: model)
                } catch ScriptAIError.wrongLanguage {
                    AIFailureReport.note(ScriptAIError.wrongLanguage, operation: operation, route: model, language: language, seconds: 0, isFinal: false)
                    // Measured on an iPhone: "In my voice" on a Japanese script came back in English. One more try; then the
                    // creator is told and the script stays as it was.
                    return try await attempt(on: model)
                }
            }
        }
        return try await RewriteRunner.run(text, tool: tool, context: context, ask: ask)
    }

    /// The most a part may answer: what it holds, or what it is asked to grow to, and half as much again, with room for the structure.
    static func rewriteTokens(for part: String, details: ScriptPromptBuilder.RewritePart) -> Int {
        let held = PromptCost.tokens(of: part)
        let asked = (details.target?.upperBound ?? 0) * 2
        return max(400, Int(Double(max(held, asked)) * 1.8) + 150)
    }

    func hooks(for text: String, context: RewriteContext) async throws -> [String] {
        beginForeground()
        defer { endForeground() }
        let plan = try await plan(for: .hooks, languages: context.sourceLanguage.map { [$0] } ?? [])
        return try await withFallback(plan, operation: "hooks", language: context.sourceLanguage?.minimalIdentifier) { model in
            let session = self.session(on: model, instructions: ScriptPromptBuilder.rewriteInstructions(voice: context.voice))
            let prompt = ScriptPromptBuilder.hooksPrompt(for: text, context: context)
            let ideas = try await self.answering { try await session.respond(to: prompt, generating: HookIdeas.self).content }
            let hooks = ideas.hooks.map {
                ScriptPromptBuilder.cleanTitle($0, language: context.sourceLanguage, preserving: context.voice?.phrases ?? [])
            }.filter { !$0.isEmpty }
            guard !hooks.isEmpty else { throw ScriptAIError.emptyResponse }
            try Self.requireLanguage(context.sourceLanguage, in: hooks.joined(separator: " "))
            return ScriptTextEditing.hookOptions(from: hooks, rotation: 0, language: context.paceLanguage)
        }
    }

    /// Whether ideas are asked for as whole briefs (a title, the angle, an opening line), or as titles alone, what the card asked for before Find
    /// inspiration: the device measurement (`InspirationDeviceTests`) compares the two.
    nonisolated(unsafe) static var writesIdeaBriefs = true

    /// Private Cloud Compute alone writes them: the iPhone's own model wrote vaguer ones ("gestão de orçamento"), and the ideas made around them
    /// were no better (`IdeaLanguageDeviceTests`, 03/11/2026). Without it, or in a language it doesn't write, there are none. A kind at a time,
    /// all at once (`IdeaIngredientList`): a kind the guardrails refuse is only that kind gone.
    func ideaIngredients(
        for topic: IdeaTopic, apartFrom others: [IdeaTopic], creator: IdeaCreator?, language: CueLanguage
    ) async throws -> IdeaIngredients {
        // Never shown: without ingredients the ideas are asked as they were.
        guard isEnabled, cloudHasRoomForIdeas else { throw ScriptAIError.modelUnavailable("") }
        guard await capabilities.cloudSupports(language.locale) else { throw ScriptAIError.unsupportedLanguage }
        let requests = IdeaIngredientKind.allCases.map { kind in
            (kind, Task { try await self.ingredientList(kind, for: topic, apartFrom: others, creator: creator, language: language) })
        }
        var ingredients = IdeaIngredients()
        var failure: (any Error)?
        await withTaskCancellationHandler {
            for (kind, request) in requests {
                do {
                    ingredients.set(try await request.value, for: kind)
                } catch {
                    logger.notice("Idea ingredients (\(kind.rawValue, privacy: .public)) not written: \(String(describing: error), privacy: .public)")
                    failure = error
                }
            }
        } onCancel: {
            for (_, request) in requests { request.cancel() }
        }
        let cleaned = ingredients.cleaned()
        if cleaned.isEmpty { throw failure ?? ScriptAIError.emptyResponse }
        return cleaned
    }

    private func ingredientList(
        _ kind: IdeaIngredientKind, for topic: IdeaTopic, apartFrom others: [IdeaTopic], creator: IdeaCreator?, language: CueLanguage
    ) async throws -> [String] {
        let session = session(on: .privateCloud, instructions: ScriptPromptBuilder.ingredientsInstructions(language: language))
        let prompt = ScriptPromptBuilder.ingredientsPrompt(kind, topic: topic, others: others, creator: creator, language: language)
        // Lower than the ideas': the subjects must read as people say them, and at 0.9 some came out odd ("Briga no carrinho da lancheira").
        let options = GenerationOptions(temperature: 0.7, maximumResponseTokens: 300)
        return try await answering { try await session.respond(to: prompt, generating: IdeaIngredientList.self, options: options).content.items }
    }

    /// Whether the iPhone model's ideas outside English are edited by Private Cloud Compute (`IdeaEdits`); the device measurement
    /// (`IdeaLanguageDeviceTests`) compares the two.
    nonisolated(unsafe) static var editsIdeas = true

    /// Private Cloud Compute can take a request for ideas: available, and this person's quota not near its limit. Ideas are a nicety; scripts and
    /// their tools need the quota (they go to Private Cloud Compute first), so the ideas give it up before it runs short.
    private var cloudHasRoomForIdeas: Bool {
        guard let privateCloud, capabilities.cloudStatus == .available else { return false }
        if case .belowLimit(let below) = privateCloud.quotaUsage.status { return !below.isApproachingLimit }
        return false
    }

    /// The batch as Private Cloud Compute edits it in `language` (`IdeaEdits`), or as it was when it can't: English (the iPhone's model writes
    /// it well), no room on Private Cloud Compute (`cloudHasRoomForIdeas`), a language it doesn't write, a refusal or a failure.
    private func edited(
        _ answers: [IdeaBriefReader.Answer], slots: [IdeaSlot], language: CueLanguage?, creator: IdeaCreator?
    ) async -> (answers: [IdeaBriefReader.Answer], slots: [IdeaSlot]) {
        guard Self.editsIdeas, let language, language.base != .english, !answers.isEmpty, cloudHasRoomForIdeas,
              await capabilities.cloudSupports(language.locale) else { return (answers, slots) }
        let session = session(on: .privateCloud, instructions: ScriptPromptBuilder.ideaEditInstructions(language: language))
        let prompt = ScriptPromptBuilder.ideaEditPrompt(answers: answers, slots: slots, language: language, creator: creator)
        let options = GenerationOptions(temperature: 0.8, maximumResponseTokens: 1_500)
        do {
            let edits = try await answering { try await session.respond(to: prompt, generating: IdeaEdits.self, options: options).content }
            lastIdeasEdited = true
            return IdeaBriefReader.edited(answers, slots: slots, by: edits.answers)
        } catch {
            logger.notice("Ideas not edited: \(String(describing: error), privacy: .public)")
            return (answers, slots)
        }
    }

    /// Find inspiration and the device measurements: the creator is waiting for these.
    func suggestIdeas(slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, inspiration: [String]) async throws -> [ThemeIdea] {
        try await suggestIdeas(slots: slots, language: language, voice: voice, creator: nil, inspiration: inspiration, priority: .waiting)
    }

    /// Ideas run on the same model as scripts, and a batch of six briefs takes seconds: fetched ahead of the taps (`prefetch`) they never start while
    /// the creator waits for something, and whatever the priority, a script, a rewrite or hooks begun meanwhile cancel them (`beginForeground`), so
    /// the script is never written behind them. Asked while Find inspiration has nothing to show (`waiting`) they count as the creator's request:
    /// filing scripts under topics stands aside for them.
    func suggestIdeas(
        slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, creator: IdeaCreator?, inspiration: [String], priority: IdeaRequestPriority
    ) async throws -> [ThemeIdea] {
        guard !slots.isEmpty else { return try await themeIdeas(for: [], language: language, voice: voice) }
        if priority == .prefetch, isBusyForeground { throw CancellationError() }
        if priority == .waiting {
            foregroundRequests += 1
            for work in backgroundWork.values { work.cancel() }
        }
        defer { if priority == .waiting { endForeground() } }
        let id = UUID()
        let work = Task {
            try await self.writeIdeas(slots: slots, language: language, voice: voice, creator: creator, inspiration: inspiration)
        }
        ideaWork[id] = work
        defer { ideaWork[id] = nil }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }

    private func writeIdeas(
        slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, creator: IdeaCreator?, inspiration: [String]
    ) async throws -> [ThemeIdea] {
        let plan = try await plan(for: .themes, languages: language.map { [$0.locale.language] } ?? [])
        let asBriefs = Self.writesIdeaBriefs
        let languageCode = language?.locale.language.minimalIdentifier
        return try await withFallback(plan, operation: "themes", language: language?.locale.identifier) { model in
            let instructions = ScriptPromptBuilder.themesInstructions(
                voice: voice, voiceBudget: model == .privateCloud ? AIRequestPolicy.cloudVoiceBudget : nil
            )
            let session = self.session(on: model, instructions: instructions)
            let prompt = ScriptPromptBuilder.themesPrompt(
                slots: slots, language: language, inspiration: inspiration, asBriefs: asBriefs, creator: creator
            )
            // A creative task: the idea is the point, not the one answer the model is surest of.
            let options = GenerationOptions(temperature: 1.0, maximumResponseTokens: 1_800)
            var ideas: [ThemeIdea] = []
            if asBriefs {
                let suggestions = try await self.answering {
                    try await session.respond(to: prompt, generating: IdeaBriefSuggestions.self, options: options).content
                }
                let written = suggestions.ideas.map { IdeaBriefReader.Answer(title: $0.title, angle: $0.angle, openingLine: $0.openingLine) }
                self.lastIdeasEdited = false
                self.lastIdeaDrafts = written
                // What the larger model writes in its own words is not edited again.
                let (answers, kept) = model == .onDevice
                    ? await self.edited(written, slots: slots, language: language, creator: creator) : (written, slots)
                ideas = IdeaBriefReader.ideas(from: answers, slots: kept, language: languageCode, phrases: voice?.phrases ?? [])
            } else {
                let suggestions = try await self.answering {
                    try await session.respond(to: prompt, generating: ThemeSuggestions.self, options: options).content
                }
                for (index, idea) in suggestions.ideas.enumerated() where index < slots.count {
                    let title = ScriptPromptBuilder.cleanTitle(idea.title, language: language?.locale.language)
                    guard !title.isEmpty else { continue }
                    // The slot says the angle and the topic; the model's own label for either is not trusted.
                    let slot = slots[index]
                    var made = ThemeIdea(
                        title: title, kind: slot.angle.kind, length: idea.minutes >= 2 ? .minutes2 : .minute1,
                        niche: slot.topic.niche ?? .lifestyle, topic: slot.topic.niche == nil ? slot.topic.label : nil
                    )
                    made.angle = slot.angle.rawValue
                    ideas.append(made)
                }
            }
            guard !ideas.isEmpty else { throw ScriptAIError.emptyResponse }
            let validated = try IdeaBriefReader.validated(ideas, language: language?.locale.language)
            self.lastIdeaModel = model
            return validated
        }
    }

    func themeIdeas(for niches: [Niche], language: CueLanguage?, voice: CreatorVoice?) async throws -> [ThemeIdea] {
        beginForeground()
        defer { endForeground() }
        let plan = try await plan(for: .themes, languages: language.map { [$0.locale.language] } ?? [])
        let known = niches.isEmpty ? [Niche.lifestyle] : niches
        return try await withFallback(plan, operation: "themes", language: language?.locale.identifier) { model in
            let instructions = ScriptPromptBuilder.themesInstructions(
                voice: voice, voiceBudget: model == .privateCloud ? AIRequestPolicy.cloudVoiceBudget : nil
            )
            let session = self.session(on: model, instructions: instructions)
            let prompt = ScriptPromptBuilder.themesPrompt(for: known, voice: voice, language: language)
            let suggestions = try await self.answering { try await session.respond(to: prompt, generating: ThemeSuggestions.self).content }
            let ideas = suggestions.ideas.compactMap { idea -> ThemeIdea? in
                let title = ScriptPromptBuilder.cleanTitle(idea.title, language: language?.locale.language)
                guard !title.isEmpty else { return nil }
                let niche = known.first { $0.label.caseInsensitiveCompare(idea.niche) == .orderedSame } ?? known[0]
                return ThemeIdea(title: title, kind: idea.kind.capitalized, length: idea.minutes >= 2 ? .minutes2 : .minute1, niche: niche)
            }
            guard !ideas.isEmpty else { throw ScriptAIError.emptyResponse }
            let validated = try IdeaBriefReader.validated(ideas, language: language?.locale.language)
            self.lastIdeaModel = model
            return validated
        }
    }

    func pickTopic(for text: String, among topics: [String]) async -> String? {
        // The small on-device model is enough, and nothing about the script leaves the iPhone. A script in a
        // language it doesn't write stays untagged rather than tagged by a guess.
        guard isEnabled, !topics.isEmpty, capabilities.deviceStatus == .available, !isBusyForeground else { return nil }
        if let language = LanguageDetector.dominantLanguage(in: text), !capabilities.deviceSupports(Self.locale(for: language)) { return nil }
        let prompt = "Topics: \(topics.joined(separator: " | "))\n\nScript:\n\(text.prefix(1500))"
        // Filing a script is never worth making a script wait: it runs behind whatever the creator asked for, is cancelled when they ask for
        // something (`beginForeground`), and is given up on after a few seconds.
        let id = UUID()
        let work = Task { () -> String? in
            let session = LanguageModelSession(
                model: SystemLanguageModel.default,
                instructions: "You file a creator's video script under one of their topics. Answer with one topic exactly as given, or none."
            )
            return try? await session.respond(to: prompt, generating: TopicChoice.self).content.topic
        }
        backgroundWork[id] = work
        let watchdog = Task {
            try? await Task.sleep(for: Self.topicLimit)
            work.cancel()
        }
        defer {
            watchdog.cancel()
            backgroundWork[id] = nil
        }
        let choice = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard let choice else { return nil }
        return topics.first { $0.caseInsensitiveCompare(choice.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }
    }

    // MARK: - What waits for what

    /// Requests the creator is waiting for (a script, a rewrite, hooks, ideas they wait for) are under way: the work that can wait (filing scripts
    /// under topics, ideas fetched ahead) stands aside. Measured on an iPhone 15 Pro: the arrow created a script, which started the filing of older
    /// ones on the same model, and the script waited behind them with nothing to show for it.
    var isBusyForeground: Bool { foregroundRequests > 0 }

    private func beginForeground() {
        foregroundRequests += 1
        for work in backgroundWork.values { work.cancel() }
        // Ideas are never worth making a script, a rewrite or hooks wait: they are asked for again later (`IdeaSuggestionService`).
        for work in ideaWork.values { work.cancel() }
    }

    private func endForeground() {
        foregroundRequests = max(0, foregroundRequests - 1)
    }

    /// How long filing a script under a topic may take.
    private static let topicLimit: Duration = .seconds(15)
    /// How long a request that answers in one piece (a rewrite, hooks, ideas) may take before the creator is told.
    static var singleAnswerLimit: Duration = .seconds(90)

    /// A request that answers in one piece, given up on (`ScriptAIError.timedOut`) when the model never does.
    func answering<T: Sendable>(_ work: @escaping @MainActor () async throws -> T) async throws -> T {
        let limit = Self.singleAnswerLimit
        let task = Task { try await work() }
        let flag = TimeoutFlag()
        let watchdog = Task {
            try? await Task.sleep(for: limit)
            if !Task.isCancelled {
                flag.isSet = true
                task.cancel()
            }
        }
        defer { watchdog.cancel() }
        do {
            return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        } catch {
            if flag.isSet, !Task.isCancelled { throw ScriptAIError.timedOut }
            throw error
        }
    }

    /// Set by the watchdog of `answering` when it gave up.
    @MainActor
    private final class TimeoutFlag {
        var isSet = false
    }

    // MARK: - Models

    /// The model for a task in the languages the request involves, or the reason none can take it.
    private func plan(
        for task: AIModelRoute.Task, languages: [Locale.Language], translation: (source: String, target: String)? = nil
    ) async throws -> AIPlan {
        guard isEnabled else { throw ScriptAIError.modelUnavailable(AIAvailability.turnedOffReason) }
        let routed: AIModelRoute.Task = switch preferredModel {
        case .privateCloud: .freePrompt
        case .onDevice: .format
        case nil: task
        }
        let planned = await planner.plan(routed, languages: languages.map(Self.locale(for:)), checksFallback: false)
        try Task.checkCancellation()
        switch planned {
        case .success(let plan):
            return plan
        case .failure(let failure):
            AIFailureReport.note(failure, operation: "\(task)", route: nil, language: languages.first?.minimalIdentifier, seconds: 0, isFinal: true)
            throw failure.error(translation: translation)
        }
    }

    /// - Parameter transformsText: the model is only changing words the creator wrote (a rewrite, a translation). The framework has guardrails made for
    ///   exactly that, which don't treat the creator's own words as a request: measured on an iPhone 15 Pro, the default ones refused a script about
    ///   cold showers ("May contain unsafe content") when asked to fit it to the length of a platform.
    func session(on model: AIModelRoute, instructions: String, transformsText: Bool = false) -> LanguageModelSession {
        if model == .privateCloud, let privateCloud {
            return LanguageModelSession(model: privateCloud, instructions: instructions)
        }
        let device = transformsText ? SystemLanguageModel(guardrails: .permissiveContentTransformations) : SystemLanguageModel.default
        return LanguageModelSession(model: device, instructions: instructions)
    }

    /// Runs `work` on the plan's model and, when the other model can do what this one couldn't *and the
    /// plan knows it is available and writes the languages*, tries once more there: the device when
    /// Private Cloud Compute is out of reach, Private Cloud Compute when a script is too long. A model
    /// already known to refuse the languages is never tried. A cancellation is passed on as it is; what
    /// still fails is explained in Cue's words. Every attempt that fails is written down (`AIFailureReport`): what was asked
    /// (`operation`, in `language`), the framework's reason and the iPhone's conditions.
    func withFallback<Result>(
        _ plan: AIPlan,
        retriesRunaway: Bool = false,
        operation: String = "script",
        language: String? = nil,
        _ work: (AIModelRoute) async throws -> Result
    ) async throws -> Result {
        try Task.checkCancellation()
        var started = ContinuousClock.now
        func note(_ error: any Error, on route: AIModelRoute, isFinal: Bool) {
            AIFailureReport.note(
                error, operation: operation, route: route, language: language, seconds: started.duration(to: .now).inSeconds, isFinal: isFinal
            )
            started = .now
        }
        do {
            return try await work(plan.route)
        } catch {
            var error = error
            var failure = AIFailure(error)
            if failure == .tooLong, retriesRunaway, plan.route == .onDevice {
                note(error, on: plan.route, isFinal: false)
                do {
                    return try await work(plan.route)
                } catch let second {
                    error = second
                    failure = AIFailure(second)
                }
            }
            var fallback = plan.fallback(from: plan.route, after: failure)
            if fallback == nil, let languages = plan.deferredCloudLanguages, plan.route.fallback(after: failure) == .privateCloud {
                if case .success(let checked) = await planner.plan(.freePrompt, languages: languages), checked.route == .privateCloud {
                    fallback = .privateCloud
                }
            }
            try Task.checkCancellation()
            guard let fallback else {
                note(error, on: plan.route, isFinal: true)
                throw Self.explained(error, failure: failure)
            }
            note(error, on: plan.route, isFinal: false)
            do {
                return try await work(fallback)
            } catch {
                note(error, on: fallback, isFinal: true)
                throw Self.explained(error, failure: AIFailure(error))
            }
        }
    }

    /// The framework's own message for a long script or a missing language is written for
    /// developers; the creator gets Cue's.
    private static func explained(_ error: any Error, failure: AIFailure) -> any Error {
        switch failure {
        case .timedOut: ScriptAIError.timedOut
        case .tooLong: ScriptAIError.tooLong
        case .unsupportedLanguage: ScriptAIError.unsupportedLanguage
        case .modelPreparing: ScriptAIError.modelPreparing
        case .rateLimited: ScriptAIError.rateLimited
        case .cancelled: CancellationError()
        case .declined: ScriptAIError.declined
        case .cloudUnreachable, .other: error
        }
    }

    /// Why the last answer was empty, for the console and the device measurements (never shown, never the creator's words).
    nonisolated(unsafe) static var lastEmptyReason: String?

    private static func noteEmpty(_ reason: String) {
        lastEmptyReason = reason
        Logger(subsystem: "studio.cue", category: "ScriptAI").notice("Empty answer: \(reason, privacy: .public)")
    }

    /// Tokens the answer may take: three a word of the longest script the request asks the model for (more than the platform's own, `askedWords`), and
    /// room for the structure around it. Cut short, a script written for the doubled ask came back with its last block unfinished.
    static func responseTokens(for request: ScriptRequest, on route: AIModelRoute = .onDevice) -> Int {
        if route == .privateCloud, request.durationPolicy == .informative { return 4_096 }
        let words = ScriptPromptBuilder.askedRange(for: request.targetRange, on: route, language: request.language).high
        return min(route == .privateCloud ? AIRequestPolicy.cloudResponseTokens : 1_800, max(600, words * 3 + 350))
    }

    /// The script out of an answer that stopped before it was complete: needs at least two blocks with text and half
    /// the words asked for (or one block with most of them), and not more than twice what was asked, so a few lines before a failure, or a block that
    /// ran on, are never passed off as a script.
    static func rescued(_ partial: ScriptDraft.PartiallyGenerated?, request: ScriptRequest) -> ScriptDraft? {
        guard let partial else { return nil }
        let blocks = (partial.blocks ?? []).compactMap { block -> ScriptDraft.Block? in
            guard let text = block.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return ScriptDraft.Block(label: block.label ?? "", text: text)
        }
        let words = blocks.reduce(0) { $0 + ReadTime.wordCount(in: CueParser.stripCues($1.text)) }
        let low = ReadTime.words(for: request.targetRange.lowerBound, language: request.language)
        let high = ScriptPromptBuilder.askedRange(for: request.targetRange, language: request.language).high
        guard words >= max(15, low / 2), words <= high * 2 else { return nil }
        // One block alone is a script only when it holds most of one: measured on an iPhone 15 Pro the model sometimes put the whole script in its first
        // block and stopped (103 to 120 words), and sometimes ran on in it without end (more than a thousand), which is not one.
        guard blocks.count >= 2 || Double(words) >= Double(low) * 0.7 else { return nil }
        return ScriptDraft(title: partial.title ?? "", blocks: blocks, statesFacts: partial.statesFacts ?? false)
    }

    /// The words of a draft as it arrives (blocks still being written included).
    static func words(in partial: ScriptDraft.PartiallyGenerated) -> Int {
        (partial.blocks ?? []).reduce(0) { $0 + ReadTime.wordCount(in: $1.text ?? "") }
    }

    /// How often the words of a draft being written are counted for the percentage.
    static let countInterval: Duration = .milliseconds(200)

    /// Characters of instructions and prompt below which a request can't fill the model's context by itself.
    private static let smallInput = 3_000

    // MARK: - Languages

    /// The locale the models are asked about for a language: Cue's own when it is one it offers.
    private static func locale(for language: Locale.Language) -> Locale {
        CueLanguage.matching(language: language).map(\.locale) ?? Locale(identifier: language.maximalIdentifier)
    }

    private static func name(of language: Locale.Language) -> String {
        CueLanguage.matching(language: language)?.localizedName
            ?? (InterfaceLocale.current ?? .current).localizedString(forIdentifier: language.minimalIdentifier)
            ?? language.minimalIdentifier
    }

    /// Nothing the model wrote replaces the creator's words if it isn't in the language asked for.
    static func requireLanguage(_ expected: Locale.Language?, in text: String) throws {
        guard let expected, !OutputLanguageCheck.isPlausible(text, in: expected) else { return }
        throw ScriptAIError.wrongLanguage
    }
}
