//
//  IdeaPromptLocaleTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The ideas' prompts for a country other than the language's own (`IdeaLocale`): the theme prompt, the ingredients and the edit name it ("Spanish
/// (Argentina)", "people in Argentina", "The person's locale is es_AR."), the language alone names no country, and nil is today's text.
struct IdeaPromptLocaleTests {
    private static let finance = IdeaTopic(name: Niche.finance.promptName, label: Niche.finance.label, niche: .finance)
    private static let slot = IdeaSlot(angle: .myth, topic: finance)
    private static let answer = IdeaBriefReader.Answer(title: "Mitos del ahorro", angle: "Desmiente tres.", openingLine: "¿Ahorrar es aburrido?")

    /// Every idea prompt for `language` and `locale`, the iPhone model's and Private Cloud Compute's.
    private func prompts(_ language: CueLanguage, _ locale: String?) -> [String] {
        let locale = locale.map(Locale.init(identifier:))
        return [
            ScriptPromptBuilder.themesPrompt(slots: [Self.slot], language: language, locale: locale, asBriefs: true),
            ScriptPromptBuilder.themesPrompt(for: [.finance], language: language, locale: locale),
            ScriptPromptBuilder.ingredientsInstructions(language: language, locale: locale),
            ScriptPromptBuilder.ingredientsPrompt(.belief, topic: Self.finance, language: language, locale: locale),
            ScriptPromptBuilder.ideaEditInstructions(language: language, locale: locale),
            ScriptPromptBuilder.ideaEditPrompt(answers: [Self.answer], slots: [Self.slot], language: language, locale: locale),
        ]
    }

    /// Nil, or the language's own locale, is what the twenty languages were always asked.
    @Test(arguments: [(CueLanguage.spanish, "es-ES"), (.portugueseBrazil, "pt-BR"), (.english, "en-US"), (.french, "fr-FR"), (.german, "de-DE")])
    func theLanguagesOwnCountryIsTodaysText(language: CueLanguage, own: String) {
        #expect(prompts(language, own) == prompts(language, nil))
        #expect(ScriptPromptBuilder.ingredientsInstructions(language: language)
            == ScriptPromptBuilder.ingredientsInstructions(language: language, locale: nil))
    }

    /// An es-419 interface on an Argentinian iPhone: every prompt says Argentina, none says Spain.
    @Test(arguments: [("es-AR", "Argentina", "es_AR"), ("es-MX", "Mexico", "es_MX")])
    func latinAmericasIdeasNeverSaySpain(locale: String, country: String, phrase: String) {
        let prompts = prompts(.spanish, locale)
        for prompt in prompts {
            #expect(!prompt.contains("Spain") && !prompt.contains("es_ES"), "\(prompt)")
        }
        #expect(prompts[0].contains("Write the ideas in Spanish (\(country))."))
        #expect(prompts[1].contains("Write the ideas in Spanish (\(country))."))
        #expect(prompts[2].hasPrefix("The person's locale is \(phrase)."))
        #expect(prompts[2].contains("You MUST respond in Spanish (\(country))") && prompts[2].contains("cultural contexts of \(country)"))
        #expect(prompts[3].contains("people in \(country)") && prompts[3].hasSuffix("Write them in Spanish (\(country))."))
        #expect(prompts[4].hasPrefix("The person's locale is \(phrase).") && prompts[4].contains("a creator in \(country)"))
        #expect(prompts[5].contains("natural Spanish (\(country)), as a creator from \(country)"))
    }

    /// Where Private Cloud Compute doesn't write the creator's country (D9): the language alone, no country, no locale phrase, and still not Spain.
    @Test func theLanguageAloneNamesNoCountry() {
        let prompts = prompts(.spanish, "es")
        for prompt in prompts {
            #expect(!prompt.contains("Spain") && !prompt.contains("es_ES") && !prompt.contains("The person's locale"), "\(prompt)")
        }
        #expect(prompts[3].contains("many people hold") && prompts[3].hasSuffix("Write them in Spanish."))
        #expect(prompts[5].contains("natural Spanish, as a native creator"))
    }

    /// British English ideas are told so, as U.S. English never was: the locale phrase and the native answer with the United Kingdom.
    @Test func britishIdeasAreToldTheirCountry() {
        let instructions = ScriptPromptBuilder.ingredientsInstructions(language: .english, locale: Locale(identifier: "en-GB"))
        #expect(instructions.hasPrefix("The person's locale is en_GB."))
        #expect(instructions.contains("You MUST respond in English (United Kingdom)") && instructions.contains("United Kingdom"))
        #expect(!ScriptPromptBuilder.ingredientsInstructions(language: .english).contains("You MUST respond"))
        #expect(!ScriptPromptBuilder.ingredientsInstructions(language: .english, locale: Locale(identifier: "en")).contains("You MUST respond"))
    }
}
