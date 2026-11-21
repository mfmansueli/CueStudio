//
//  RewriteContext.swift
//  Cue Studio
//

import Foundation

/// What a rewrite tool needs to know besides the text.
nonisolated struct RewriteContext: Hashable, Sendable {
    var structure: ScriptStructure
    var platform: Platform
    var idealRange: ClosedRange<TimeInterval>
    /// Target language for the translate tool.
    var language: CueLanguage?
    /// The language the script is written in (its own, or read from its text), when it can be told:
    /// what a rewrite must keep, what a translation starts from. Checked against the model's languages
    /// before anything is sent.
    var sourceLanguage: Locale.Language?
    /// The creator's own regional variant of `sourceLanguage` ("en-GB", "pt-PT", "es-AR") for a script on Auto-detect, from the iPhone's
    /// language list by the rule generation reads it with (`autoVariant`): each model keeps it where it writes it, and writes the language
    /// otherwise (`ScriptAIService.resolvingVariant`). Nil for a language the creator picked (a variant picked is `sourceLanguage` itself), and
    /// when the list names the language as Cue writes it (pt-BR, es-ES).
    var sourceVariant: Locale?
    /// The creator's voice, for "In my voice" and hooks.
    var voice: CreatorVoice?
    /// The voice's rules alone (`CreatorVoice.restrictionsOnly`) when "Write in my voice" is on: every other tool keeps them (the owner's B9;
    /// §11, A2). Nil when it is off.
    var rules: CreatorVoice?
    /// A passage the creator selected, not the whole script: its "Rewrite" says it another way (`ScriptPromptBuilder.instruction(for:context:)`).
    var isPassage = false
    /// "Adjust" › Too long, kept in the profile: what "In my voice" makes shorter (`ScriptPromptBuilder.instruction(for:context:)`).
    var shortening: TooLongCause?
    /// The brief a sponsored ad was written from (`Script.brand`): every tool keeps what it must and must never say.
    var brand: BrandBrief?

    /// The script's language as Cue offers it, whose pace sets how many words the platform's seconds hold (`ReadTime.pace(for:)`).
    var paceLanguage: CueLanguage? { sourceLanguage.flatMap(CueLanguage.matching(language:)) }

    /// What a tool's result is written in, a translation's aside: the creator's variant when there is one, else the script's language.
    var writtenLanguage: Locale.Language? { sourceVariant?.language ?? sourceLanguage }

    /// The variant of a language read from a script's words (`detected`) that the iPhone lists (`systemLanguages`), as Auto-detect writes it
    /// (`CueLanguage.variant(among:acceptingAnyVariant:)`), when it isn't the language as Cue writes it: en-GB or pt-PT, never pt-BR or es-ES,
    /// so the twenty languages are told what they always were.
    static func autoVariant(of detected: Locale.Language?, among systemLanguages: [String]) -> Locale? {
        guard let language = detected.flatMap(CueLanguage.matching(language:)),
              let variant = language.variant(among: systemLanguages, acceptingAnyVariant: true),
              variant.identifier(.bcp47) != language.locale.identifier(.bcp47) else { return nil }
        return variant
    }
}
