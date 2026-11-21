//
//  ScriptAIService+IdeaIngredients.swift
//  Cue Studio
//

import Foundation
import FoundationModels

/// One kind of a topic's ingredients, as Private Cloud Compute writes it (`ideaIngredients`).
extension ScriptAIService {
    /// - Parameter locale: where the ideas are for (`ideaLocale`), nil for the language's own.
    func ingredientList(
        _ kind: IdeaIngredientKind, for topic: IdeaTopic, apartFrom others: [IdeaTopic], creator: IdeaCreator?, language: CueLanguage,
        locale: Locale?
    ) async throws -> [String] {
        let instructions = ScriptPromptBuilder.ingredientsInstructions(language: language, locale: locale)
        let session = session(on: .privateCloud, instructions: instructions)
        let prompt = ScriptPromptBuilder.ingredientsPrompt(kind, topic: topic, others: others, creator: creator, language: language, locale: locale)
        // Lower than the ideas': the subjects must read as people say them, and at 0.9 some came out odd ("Briga no carrinho da lancheira").
        let options = GenerationOptions(temperature: 0.7, maximumResponseTokens: 300)
        return try await answering { try await session.respond(to: prompt, generating: IdeaIngredientList.self, options: options).content.items }
    }
}
