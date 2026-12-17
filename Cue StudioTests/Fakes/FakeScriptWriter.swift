//
//  FakeScriptWriter.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

@MainActor
final class FakeScriptWriter: ScriptWriting {
    var isEnabled = true
    var availability = AIAvailability(onDevice: true, privateCloud: true, reason: nil)
    var generatedText = "Hey there. [pause]\n\nThis is the body.\n\nFollow for more."
    var generatedTitle = "Generated title"
    var statesFacts = false
    var rewrittenText = "Rewritten with energy!"
    /// What a rewrite of these exact words gives instead of `rewrittenText` (a translation's title, asked on its own).
    var rewrittenBySource: [String: String] = [:]
    /// Runs while a rewrite is with the model (before it answers): a Stop, or typing, meanwhile.
    var whileRewriting: (@MainActor () -> Void)?
    var hookIdeas = ["New hook one.", "New hook two.", "New hook three."]
    var ideas: [ThemeIdea] = []
    var error: Error?
    /// Set, the writer says it can't write the request's languages (what the real one decides from the model).
    var writingFailureToReturn: AIPlanFailure?
    /// Languages (ISO codes) the model doesn't write: a request that asks one of them is told so, the way the planner does.
    var languagesNotWritten: Set<String> = []
    private(set) var lastRequest: ScriptRequest?
    private(set) var lastRewrite: (tool: ScriptTool, context: RewriteContext)?
    /// The words the last rewrite was asked of.
    private(set) var lastRewrittenSource: String?
    private(set) var hooksRequested = 0
    /// A request the creator is waiting for is under way (topic filing stands aside).
    var isBusyForeground = false
    /// The topic the model files a script under; nil is "none fits".
    var topicToPick: String?
    private(set) var topicsAsked = 0
    /// What the writer tells the page's meter before it answers.
    var eventsToReport: [ScriptWritingEvent] = []
    /// The meter the last script was written with.
    private(set) var lastMeter: WritingProgressMeter?
    /// What `suggestIdeas` answers, one batch for each request (the last one again when they run out); empty: the fake `ideas`.
    var suggestionBatches: [[ThemeIdea]] = []
    private(set) var suggestionRequests: [(slots: [IdeaSlot], inspiration: [String])] = []
    /// The locale each batch was asked for (`IdeaLocale`; nil: the language's own).
    private(set) var suggestionLocales: [Locale?] = []
    /// Who each batch of ideas was asked for (`IdeaCreator`).
    private(set) var suggestionCreators: [IdeaCreator?] = []
    /// How each request for ideas was asked (a prefetch, or the creator waiting).
    private(set) var suggestionPriorities: [IdeaRequestPriority] = []
    /// Set, a request for ideas waits until it is false again (or is cancelled): a model still writing.
    var holdsSuggestions = false
    /// Requests for ideas that were cancelled while they waited.
    private(set) var cancelledSuggestions = 0
    /// What `ideaIngredients` answers for every topic; nil: they can't be written (no Private Cloud Compute).
    var ingredients: IdeaIngredients?
    /// The topics (by the name the model reads), the creator's other topics and the languages ingredients were asked for, in order.
    private(set) var ingredientRequests: [(topic: String, others: [String], language: CueLanguage)] = []
    /// The locale each ingredient request was for (`IdeaLocale`; nil: the language's own).
    private(set) var ingredientLocales: [Locale?] = []
    /// Who each request for ingredients was for.
    private(set) var ingredientCreators: [IdeaCreator?] = []
    private var interruptsSuggestions = false

    /// A script begins, as on the real writer (`beginForeground`): the creator waits for it, and ideas being written stand aside.
    func beginScript() {
        isBusyForeground = true
        interruptsSuggestions = true
    }

    func endScript() {
        isBusyForeground = false
        interruptsSuggestions = false
    }

    var isAvailable: Bool {
        get { availability.isAvailable }
        set { availability = newValue ? AIAvailability(onDevice: true, privateCloud: true, reason: nil) : .unavailable }
    }

    func writingFailure(in languages: [Locale.Language]) -> AIPlanFailure? {
        if let writingFailureToReturn { return writingFailureToReturn }
        let missing = languages.first { languagesNotWritten.contains($0.languageCode?.identifier ?? "") }
        return missing.map { .unsupportedLanguage($0) }
    }

    func generate(_ request: ScriptRequest) async throws -> GeneratedScript {
        if let error { throw error }
        lastRequest = request
        switch request.source {
        case .prompt:
            guard availability.isAvailable else { throw ScriptAIError.modelUnavailable(availability.reason ?? "") }
            return GeneratedScript(
                title: generatedTitle, text: generatedText, usedLanguageModel: true,
                needsFactCheck: request.isFactualTopic || statesFacts, model: .privateCloud
            )
        }
    }

    func generate(_ request: ScriptRequest, reporting meter: WritingProgressMeter?) async throws -> GeneratedScript {
        lastMeter = meter
        for event in eventsToReport { meter?.record(event) }
        return try await generate(request)
    }

    func rewrite(_ text: String, with tool: ScriptTool, context: RewriteContext) async throws -> String {
        if let error { throw error }
        guard availability.isAvailable else { throw ScriptAIError.modelUnavailable(availability.reason ?? "") }
        lastRewrite = (tool, context)
        lastRewrittenSource = text
        whileRewriting?()
        return rewrittenBySource[text] ?? rewrittenText
    }

    func hooks(for text: String, context: RewriteContext) async throws -> [String] {
        if let error { throw error }
        guard availability.isAvailable else { throw ScriptAIError.modelUnavailable(availability.reason ?? "") }
        hooksRequested += 1
        return hookIdeas
    }

    func themeIdeas(for niches: [Niche], language: CueLanguage?, voice: CreatorVoice?) async throws -> [ThemeIdea] {
        if let error { throw error }
        guard availability.isAvailable else { throw ScriptAIError.modelUnavailable(availability.reason ?? "") }
        return ideas
    }

    func suggestIdeas(slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, inspiration: [String]) async throws -> [ThemeIdea] {
        try await suggestIdeas(slots: slots, language: language, voice: voice, creator: nil, inspiration: inspiration, priority: .waiting)
    }

    /// As the real writer: a prefetch is refused while the creator waits for something else.
    func suggestIdeas(
        slots: [IdeaSlot], language: CueLanguage?, locale: Locale?, voice: CreatorVoice?, creator: IdeaCreator?, inspiration: [String],
        priority: IdeaRequestPriority
    ) async throws -> [ThemeIdea] {
        if priority == .prefetch, isBusyForeground { throw CancellationError() }
        suggestionRequests.append((slots, inspiration))
        suggestionLocales.append(locale)
        suggestionCreators.append(creator)
        suggestionPriorities.append(priority)
        do {
            while holdsSuggestions {
                if interruptsSuggestions { throw CancellationError() }
                try await Task.sleep(for: .milliseconds(5))
            }
        } catch {
            cancelledSuggestions += 1
            throw error
        }
        if let error { throw error }
        guard availability.isAvailable else { throw ScriptAIError.modelUnavailable(availability.reason ?? "") }
        guard !suggestionBatches.isEmpty else { return ideas }
        return suggestionBatches[min(suggestionRequests.count - 1, suggestionBatches.count - 1)]
    }

    func ideaIngredients(
        for topic: IdeaTopic, apartFrom others: [IdeaTopic], creator: IdeaCreator?, language: CueLanguage, locale: Locale?
    ) async throws -> IdeaIngredients {
        ingredientRequests.append((topic.name, others.map(\.name), language))
        ingredientLocales.append(locale)
        ingredientCreators.append(creator)
        guard let ingredients else { throw ScriptAIError.modelUnavailable("") }
        return ingredients
    }

    func pickTopic(for text: String, among topics: [String]) async -> String? {
        topicsAsked += 1
        return topicToPick
    }
}
