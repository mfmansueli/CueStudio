//
//  ScriptWriting.swift
//  Cue Studio
//

import Foundation

/// Drafts and rewrites scripts with Apple Intelligence. Screens depend on this protocol so tests
/// can use a fake writer.
protocol ScriptWriting: AnyObject {
    /// The creator's master switch (Settings › Privacy & AI data › Apple Intelligence). Off, no AI feature is offered.
    var isEnabled: Bool { get set }

    /// Which models can run right now.
    var availability: AIAvailability { get }

    /// Drafts a script. A format falls back to its structured draft when no model is available;
    /// a free prompt throws `ScriptAIError.modelUnavailable`.
    func generate(_ request: ScriptRequest) async throws -> GeneratedScript

    /// Drafts a script and tells `meter` what it is doing as it goes (the percentage on the star and the page). The caller finishes the meter.
    func generate(_ request: ScriptRequest, reporting meter: WritingProgressMeter?) async throws -> GeneratedScript

    /// Rewrites `text` with a tool. Throws `ScriptAIError.modelUnavailable` without a model.
    func rewrite(_ text: String, with tool: ScriptTool, context: RewriteContext) async throws -> String

    /// Rewrites `text` with a tool and says what was done: the script is worked on a part at a time and a part that can't do what the tool says is left as
    /// it was, so what is told to the creator must be what happened (`RewriteResult`).
    func rewriteReported(_ text: String, with tool: ScriptTool, context: RewriteContext) async throws -> RewriteResult

    /// Three new opening lines for the script.
    func hooks(for text: String, context: RewriteContext) async throws -> [String]

    /// Fresh video ideas for the creator's niches, in the creator's voice when there is one (their topics and what they know of who is watching).
    /// Ideas written in `language` (the interface's, where they are shown), or the model's choice.
    func themeIdeas(for niches: [Niche], language: CueLanguage?, voice: CreatorVoice?) async throws -> [ThemeIdea]

    /// Fresh video ideas, one for each slot (an angle on one of the creator's topics, the ones typed and the ones only the voice offers among them),
    /// in the direction of what the creator has been writing (`inspiration`): what the card's "another idea" draws from. A writer that can't tell the
    /// topics apart answers as `themeIdeas(for:)` does.
    func suggestIdeas(slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, inspiration: [String]) async throws -> [ThemeIdea]

    /// `suggestIdeas` as whole briefs (`ThemeIdea.brief`), asked `priority` (`IdeaRequestPriority`): a prefetch never makes a script wait. They are
    /// for `creator` (who they are, what their videos are for), when the creator said, and for `locale` (`IdeaLocale`: a regional interface's
    /// country), nil for the language's own.
    func suggestIdeas(
        slots: [IdeaSlot], language: CueLanguage?, locale: Locale?, voice: CreatorVoice?, creator: IdeaCreator?, inspiration: [String],
        priority: IdeaRequestPriority
    ) async throws -> [ThemeIdea]

    /// The concrete things `topic`'s videos can be about in `language` for `locale`'s people (nil: the language's own), for `creator`'s viewers and
    /// clear of the creator's `others` topics, for its ideas to be made around (`IdeaIngredients`). Throws when they can't be written now; the ideas
    /// are then asked without them.
    func ideaIngredients(
        for topic: IdeaTopic, apartFrom others: [IdeaTopic], creator: IdeaCreator?, language: CueLanguage, locale: Locale?
    ) async throws -> IdeaIngredients

    /// Why Apple Intelligence can't write in `languages` right now (a translation lists both), told before
    /// anything is sent; nil when it can. Being available says nothing about a language.
    func writingFailure(in languages: [Locale.Language]) -> AIPlanFailure?

    /// A request the creator is waiting for is under way: work that can wait (filing scripts under topics) stands aside until it ends.
    var isBusyForeground: Bool { get }

    /// Which of the creator's topics (their names) a script is about, chosen on this iPhone; nil when none fits or
    /// no model can tell.
    func pickTopic(for text: String, among topics: [String]) async -> String?
}

extension ScriptWriting {
    /// A writer that can't tell how far it is (tests, the structured draft) says nothing until the script is there.
    func generate(_ request: ScriptRequest, reporting meter: WritingProgressMeter?) async throws -> GeneratedScript {
        try await generate(request)
    }

    func suggestIdeas(slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, inspiration: [String]) async throws -> [ThemeIdea] {
        try await themeIdeas(for: slots.compactMap(\.topic.niche), language: language, voice: voice)
    }

    /// A writer with no queue of its own (tests, the structured draft) answers every request the same way.
    func suggestIdeas(
        slots: [IdeaSlot], language: CueLanguage?, locale: Locale?, voice: CreatorVoice?, creator: IdeaCreator?, inspiration: [String],
        priority: IdeaRequestPriority
    ) async throws -> [ThemeIdea] {
        try await suggestIdeas(slots: slots, language: language, voice: voice, inspiration: inspiration)
    }

    /// For the language's own locale.
    func suggestIdeas(
        slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, creator: IdeaCreator?, inspiration: [String], priority: IdeaRequestPriority
    ) async throws -> [ThemeIdea] {
        try await suggestIdeas(
            slots: slots, language: language, locale: nil, voice: voice, creator: creator, inspiration: inspiration, priority: priority
        )
    }

    /// For the language's own locale.
    func ideaIngredients(
        for topic: IdeaTopic, apartFrom others: [IdeaTopic], creator: IdeaCreator?, language: CueLanguage
    ) async throws -> IdeaIngredients {
        try await ideaIngredients(for: topic, apartFrom: others, creator: creator, language: language, locale: nil)
    }

    /// For no one in particular (the device measurements).
    func suggestIdeas(
        slots: [IdeaSlot], language: CueLanguage?, voice: CreatorVoice?, inspiration: [String], priority: IdeaRequestPriority
    ) async throws -> [ThemeIdea] {
        try await suggestIdeas(slots: slots, language: language, voice: voice, creator: nil, inspiration: inspiration, priority: priority)
    }

    /// A writer that edits in one piece reports it as one part, done.
    func rewriteReported(_ text: String, with tool: ScriptTool, context: RewriteContext) async throws -> RewriteResult {
        RewriteResult(text: try await rewrite(text, with: tool, context: context), parts: 1, leftAsWritten: 0)
    }

    /// Writers that run nothing in the background (tests, a device without Apple Intelligence) are never busy.
    var isBusyForeground: Bool { false }

    /// Writers that don't know languages (tests) take any.
    func writingFailure(in languages: [Locale.Language]) -> AIPlanFailure? { nil }

    /// Writers that can't choose (tests, a device without Apple Intelligence) leave the script untagged.
    func pickTopic(for text: String, among topics: [String]) async -> String? { nil }

    var isLanguageModelAvailable: Bool { isEnabled && availability.isAvailable }

    /// Whether Apple Intelligence can draft in `languages` now (a translation lists both), with why not; told before anything is sent.
    /// No languages tells only what doesn't depend on one (Cue's switch, the iPhone, the iOS switch, the model).
    func drafting(in languages: [Locale.Language]) -> DraftingAvailability {
        DraftingAvailability(isEnabled: isEnabled, failure: writingFailure(in: languages), availability: availability)
    }

    /// `drafting(in:)` for one of Cue's languages; nil (Auto-detect, not known yet) asks nothing about a language.
    func drafting(in language: CueLanguage?) -> DraftingAvailability {
        drafting(in: language.map { [$0.locale.language] } ?? [])
    }
}
