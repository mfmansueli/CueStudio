//
//  LocaleContractCapture.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// What Cue sends for one cell of the locale contract (`LocaleContractGoldenTests`), field by field, in a fixed order: the request the card makes,
/// Apple Intelligence's instructions and prompt on each route, Ultra's four calls, every tool of the script page, the ideas, the model the
/// planner picks, the recognizer speech gets and the agreement lines. Built the way the app builds each (the factory, `AIRequestPolicy.prepare`,
/// the page's `RewriteContext`, `LanguageService`), with nothing random and no clock: the same cell gives the same text on every run.
@MainActor
enum LocaleContractCapture {
    typealias Field = (name: String, text: String)

    // MARK: - Fixed inputs

    /// A script of about seventy words in the cell's language, with two stage cues: what the tools, Ultra's check and polish, and speech read.
    static func script(in language: CueLanguage) -> String {
        switch language {
        case .portugueseBrazil:
            "Dá pra ficar pronta em cinco minutos, sério. [pause] Muita gente acha que maquiagem rápida fica feia, mas o segredo é a ordem. "
                + "Primeiro, hidratante com cor. Depois, corretivo só onde precisa. Em seguida, máscara de cílios e um pouco de blush cremoso nas "
                + "bochechas. [smile] Por último, um batom que você pode espalhar com o dedo. Testa amanhã de manhã e me conta quanto tempo levou."
        case .spanish:
            "No todas las tazas de cerámica son iguales. [pause] Nosotros lo vemos cada día en el taller. Primero, mira la base: una taza bien "
                + "hecha tiene la base lisa y sin grietas. Después, toca el esmalte: tiene que ser uniforme, sin burbujas. Por último, levántala: "
                + "el peso debe sentirse equilibrado en la mano. [smile] Si tu taza pasa estas tres pruebas, te va a durar años. Síguenos para ver "
                + "cómo las hacemos."
        case .french:
            "Dimanche soir, frigo presque vide, et pourtant on va bien manger. [pause] Il me reste deux carottes, un oignon, trois œufs et un fond "
                + "de fromage. On coupe les légumes en petits morceaux et on les fait revenir cinq minutes. On ajoute les œufs battus, on parsème le "
                + "fromage et on couvre. [smile] Dix minutes plus tard, une frittata dorée et zéro gaspillage. Dites-moi en commentaire ce qui reste "
                + "dans votre frigo ce soir."
        default:
            "Your workout starts before the first squat. [pause] Most people skip the warm-up because it feels like wasted time. It isn't. Five "
                + "minutes of easy movement wakes up your hips, your knees and your back. Start with ten slow squats, then twenty arm circles, then "
                + "a minute of marching in place. [smile] Do this before every session this week and notice how much better the first set feels. "
                + "Save this for your next workout."
        }
    }

    /// What Translate is asked to translate into: English, or Spanish for an English script.
    static func translationTarget(for language: CueLanguage) -> CueLanguage {
        language == .english ? .spanish : .english
    }

    /// The fixed ideal range of the script page's tools (the network's own range comes from `PlatformRules.json`, which isn't a language matter).
    static let idealRange: ClosedRange<TimeInterval> = 30...60

    /// Three answers of Apple Intelligence's: the device alone; the device and Private Cloud Compute with the same languages; and each model's
    /// locales by full identifier, the device without the regional variants and Private Cloud Compute with some of them.
    static let capabilities: [(name: String, value: FakeAIModelCapabilities)] = {
        let isoCodes = FakeAIModelCapabilities().deviceLanguages
        return [
            ("deviceOnly", FakeAIModelCapabilities()),
            ("deviceAndCloud", FakeAIModelCapabilities(cloud: .available, cloudLanguages: isoCodes)),
            (
                "byIdentifier",
                FakeAIModelCapabilities(
                    cloud: .available, deviceLocales: ["en-US", "es-ES", "pt-BR", "fr-FR"],
                    cloudLocales: ["en-US", "en-GB", "es-ES", "es-MX", "pt-BR", "pt-PT", "fr-FR"]
                )
            ),
        ]
    }()

    /// Two iPhones' speech: one whose recognizers know the regional variants, and one with the base languages only (pt-PT by dictation alone).
    static let speechCatalogs: [(name: String, value: FakeSpeechLocaleCatalog)] = [
        (
            "regional",
            FakeSpeechLocaleCatalog(
                transcriber: ["en-US", "en-GB", "es-ES", "es-MX", "fr-FR", "fr-CA", "pt-BR", "de-DE", "it-IT"],
                dictation: ["en-US", "en-GB", "es-ES", "es-MX", "fr-FR", "fr-CA", "pt-BR", "pt-PT"],
                defaults: ["pt": "pt-PT", "en": "en-US", "es": "es-ES", "fr": "fr-FR"]
            )
        ),
        (
            "basesOnly",
            FakeSpeechLocaleCatalog(
                transcriber: ["en-US", "es-ES", "fr-FR", "pt-BR"], dictation: ["en-US", "pt-PT"], defaults: ["pt": "pt-PT", "en": "en-US"]
            )
        ),
    ]

    // MARK: - A cell

    /// Every field of `cell`, in order.
    static func fields(of cell: LocaleContractCell) async -> [Field] {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let profile = CreatorProfileService(defaults: defaults.defaults)
        profile.profile = cell.profile.profile(cell.condition)
        let store = InMemoryAppLanguageStore(systemLocalization: cell.interfaceLocalization, systemLanguages: cell.preferredLanguages)
        let languages = LanguageService(defaults: defaults.defaults, store: store)
        languages.scriptLanguage = cell.scriptLanguage
        let factory = ScriptRequestFactory(
            profile: profile, scriptLanguage: languages.scriptLanguage, interfaceLanguage: languages.interfaceLanguage,
            preferredLanguages: languages.systemLanguages
        )
        let request = factory.request(idea: cell.idea, platform: .tiktok, format: nil)
        let ultra = factory.request(idea: cell.idea, platform: .tiktok, format: nil, engine: .ultra)
        let context = rewriteContext(for: cell, profile: profile)
        let text = script(in: cell.profile.language)
        let target = translationTarget(for: cell.profile.language)
        // Ideas are in the interface's language as `IdeaSuggestionService` is given it (`LanguageService.ideasLanguage`), for the country
        // `IdeaLocale` finds (`ideasLocale`), as the models that write it are asked.
        let interface = languages.ideasLanguage
        let ideaLocale = ScriptPromptBuilder.ideasRegion(interface, languages.ideasLocale)

        var fields: [Field] = [("interface", "\(languages.interfaceLanguage.rawValue) (\(languages.interfaceLocalization))")]
        fields += scriptFields(request)
        fields += ultraFields(ultra, script: text)
        fields += rewriteFields(context, script: text, target: target)
        fields += ideaFields(cell, profile: profile, interface: interface, locale: ideaLocale)
        fields += await plannerFields(request, context: context, interface: interface, target: target)
        fields += await speechFields(cell, languages: languages)
        fields += agreementFields(request)
        return fields
    }

    /// The page's context for a script of this cell, as `ScriptDetailViewModel.rewriteContext` makes it: the script's own language when it was
    /// picked, read from the words on Auto-detect with the iPhone's variant of it (`RewriteContext.autoVariant`).
    private static func rewriteContext(for cell: LocaleContractCell, profile: CreatorProfileService) -> RewriteContext {
        let text = script(in: cell.profile.language)
        let source = cell.scriptLanguage?.locale.language ?? LanguageDetector.dominantLanguage(in: text)
        let variant = cell.scriptLanguage == nil ? RewriteContext.autoVariant(of: source, among: cell.preferredLanguages) : nil
        return RewriteContext(
            structure: .generic, platform: .tiktok, idealRange: idealRange, language: translationTarget(for: cell.profile.language),
            sourceLanguage: source, sourceVariant: variant, voice: profile.profile.voice(inLanguage: source?.languageCode?.identifier, idea: text),
            rules: profile.writesInMyVoice ? profile.profile.voice.restrictionsOnly : nil
        )
    }

    // MARK: - Apple Intelligence

    private static func scriptFields(_ request: ScriptRequest) -> [Field] {
        var fields: [Field] = [("script.request", describe(request))]
        for route in [AIModelRoute.onDevice, .privateCloud] {
            let prepared = AIRequestPolicy.prepare(request, on: route)
            fields.append(("script.\(route.rawValue).instructions", ScriptPromptBuilder.instructions(for: prepared)))
            fields.append(("script.\(route.rawValue).instructionsInsisting", ScriptPromptBuilder.instructions(for: prepared, insistsOnLanguage: true)))
            fields.append(("script.\(route.rawValue).prompt", ScriptPromptBuilder.prompt(for: prepared)))
        }
        return fields
    }

    /// Every tool of the page, told as `ScriptAIService.rewriteReported` tells it on a model that writes the creator's variant: the whole voice
    /// only for "In my voice", the target for Translate.
    private static func rewriteFields(_ context: RewriteContext, script: String, target: CueLanguage) -> [Field] {
        var fields: [Field] = [("rewrite.sourceLanguage", context.writtenLanguage?.minimalIdentifier ?? "nil")]
        for tool in ScriptTool.allCases {
            let expected = tool == .translate ? target.locale.language : context.writtenLanguage
            let instructions = ScriptPromptBuilder.rewriteInstructions(
                voice: tool == .inMyVoice ? context.voice : nil, rules: context.rules, register: PlatformRegister(context.platform),
                language: expected, translatingTo: tool == .translate ? target.englishName : nil, brand: context.brand
            )
            fields.append(("rewrite.\(tool.rawValue).instructions", instructions))
            fields.append(("rewrite.\(tool.rawValue).instruction", ScriptPromptBuilder.instruction(for: tool, context: context)))
        }
        fields.append(("hooks.instructions", ScriptPromptBuilder.rewriteInstructions(voice: context.voice)))
        fields.append(("hooks.prompt", ScriptPromptBuilder.hooksPrompt(for: script, context: context)))
        return fields
    }

    // MARK: - Ultra AI

    /// The draft, the claim check and the polish of a fixed draft, and the fit `UltraScriptService` asks for a script past its range.
    private static func ultraFields(_ request: ScriptRequest, script: String) -> [Field] {
        let payload = UltraPayload(request)
        var fields: [Field] = [("ultra.request", describe(request))]
        let stages = [("draft", payload.draft), ("check", payload.check(of: script)), ("review", payload.review(of: script))]
        for (name, stage) in stages {
            fields.append(("ultra.\(name).stage", stage.stage.rawValue))
            fields.append(("ultra.\(name).instructions", stage.instructions))
            fields.append(("ultra.\(name).prompt", stage.prompt))
        }
        guard case .ideal(let range) = payload.length else { return fields + [("ultra.fit", "none: the length is \(payload.length)")] }
        let fit = UltraFitRequest(
            script: script, platform: request.platform, range: range, voice: request.voice ?? request.rules,
            language: request.language?.locale.language, brand: request.brand
        ).stage
        fields.append(("ultra.fit.stage", fit.stage.rawValue))
        fields.append(("ultra.fit.instructions", fit.instructions))
        fields.append(("ultra.fit.prompt", fit.prompt))
        return fields
    }

    // MARK: - Ideas

    /// Ideas in the interface's language, as `IdeaSuggestionService` asks for them: six fixed slots (no `IdeaTaste` turn), the creator's notes as
    /// inspiration, the voice only while "Write in my voice" is on; the ingredients and the edit Private Cloud Compute is asked for around them.
    private static func ideaFields(
        _ cell: LocaleContractCell, profile: CreatorProfileService, interface: CueLanguage, locale: Locale?
    ) -> [Field] {
        let code = interface.locale.language.languageCode?.identifier
        let voice = profile.writesInMyVoice ? profile.profile.voice(inLanguage: code) : nil
        let creator = profile.profile.ideaCreator
        let topics = profile.profile.ideaTopics.isEmpty ? [IdeaTopic.lifestyle] : profile.profile.ideaTopics
        let first = topics[0], other = topics.count > 1 ? topics[1] : nil
        let slots = [
            IdeaSlot(angle: .myth, topic: first, subject: cell.profile.brief.subject),
            IdeaSlot(angle: .list, topic: first, bridge: other),
            IdeaSlot(angle: .story, topic: first, subtopic: first.subtopics.first),
            IdeaSlot(angle: .tutorial, topic: first, isOpen: true),
            IdeaSlot(angle: .comparison, topic: other ?? first),
            IdeaSlot(angle: .lesson, topic: first),
        ]
        let region = locale.map { " for \($0.identifier(.bcp47))" } ?? ""
        var fields: [Field] = [("ideas.language", interface.rawValue + region)]
        for route in [AIModelRoute.onDevice, .privateCloud] {
            let budget = route == .privateCloud ? AIRequestPolicy.cloudVoiceBudget : nil
            fields.append(("ideas.\(route.rawValue).instructions", ScriptPromptBuilder.themesInstructions(voice: voice, voiceBudget: budget)))
        }
        let notes = cell.profile.notes
        fields.append((
            "ideas.briefsPrompt",
            ScriptPromptBuilder.themesPrompt(
                slots: slots, language: interface, locale: locale, inspiration: notes, asBriefs: true, creator: creator
            )
        ))
        let titles = ScriptPromptBuilder.themesPrompt(slots: slots, language: interface, locale: locale, inspiration: notes, creator: creator)
        fields.append(("ideas.titlesPrompt", titles))
        let niches = ScriptPromptBuilder.themesPrompt(for: profile.profile.niches, voice: voice, language: interface, locale: locale)
        fields.append(("ideas.nichesPrompt", niches))
        fields.append(("ingredients.instructions", ScriptPromptBuilder.ingredientsInstructions(language: interface, locale: locale)))
        for kind in IdeaIngredientKind.allCases {
            let prompt = ScriptPromptBuilder.ingredientsPrompt(
                kind, topic: first, others: Array(topics.dropFirst()), creator: creator, language: interface, locale: locale
            )
            fields.append(("ingredients.\(kind.rawValue).prompt", prompt))
        }
        let brief = cell.profile.brief
        let answers = slots.indices.map {
            IdeaBriefReader.Answer(title: "\(brief.subject) \($0 + 1)", angle: brief.angle, openingLine: brief.openingLine)
        }
        fields.append(("ideaEdit.instructions", ScriptPromptBuilder.ideaEditInstructions(language: interface, locale: locale)))
        let edit = ScriptPromptBuilder.ideaEditPrompt(answers: answers, slots: slots, language: interface, locale: locale, creator: creator)
        fields.append(("ideaEdit.prompt", edit))
        return fields
    }

    // MARK: - Planner

    /// The model each task gets on each of `capabilities`, from the languages `ScriptAIService` asks the planner about (the request's language
    /// for a script, the page's for a tool, both for Translate, the interface's for ideas), and the creator's variant alone when the request has one.
    private static func plannerFields(
        _ request: ScriptRequest, context: RewriteContext, interface: CueLanguage, target: CueLanguage
    ) async -> [Field] {
        let scriptLanguages = request.language.map { [$0.locale] } ?? []
        let pageLanguages = context.sourceLanguage.map { [locale(for: $0)] } ?? []
        var asks: [(name: String, task: AIModelRoute.Task, languages: [Locale])] = [
            ("script", .freePrompt, scriptLanguages),
            ("format", .format, scriptLanguages),
            ("rewrite", .rewrite, pageLanguages),
            ("hooks", .hooks, pageLanguages),
            ("translate", .rewrite, [target.locale] + pageLanguages),
            ("themes", .themes, [interface.locale]),
        ]
        if let variant = request.languageVariant { asks.append(("scriptVariant", .freePrompt, [variant])) }
        var fields: [Field] = []
        for (name, answers) in capabilities {
            let planner = AIModelPlanner(capabilities: answers)
            for ask in asks {
                let result = await planner.plan(ask.task, languages: ask.languages, checksFallback: false)
                let asked = ask.languages.map { $0.identifier(.bcp47) }.joined(separator: ",")
                fields.append(("planner.\(name).\(ask.name)", "[\(asked)] → \(describe(result))"))
            }
        }
        return fields
    }

    /// `ScriptAIService.locale(for:)`: the Cue language's locale, else the language's own.
    private static func locale(for language: Locale.Language) -> Locale {
        CueLanguage.matching(language: language).map(\.locale) ?? Locale(identifier: language.maximalIdentifier)
    }

    // MARK: - Speech

    /// What Voice Following (the script's language, and one picked for it), dictation (typed words, an empty card) and captions (with the script,
    /// a take without one) ask the recognizers for, and the route each of `speechCatalogs` gives.
    private static func speechFields(_ cell: LocaleContractCell, languages: LanguageService) async -> [Field] {
        let text = script(in: cell.profile.language)
        let take = TestData.script(text: text, language: cell.scriptLanguage)
        var asks: [(name: String, request: SpeechLanguageRequest)] = [("voiceFollowing.sameAsScript", languages.speechRequest(for: take))]
        languages.voiceFollowingLanguage = cell.profile.language
        asks.append(("voiceFollowing.picked", languages.speechRequest(for: take)))
        languages.voiceFollowingLanguage = nil
        asks += [
            ("dictation.typed", languages.dictationRequest(existingText: cell.idea)),
            ("dictation.empty", languages.dictationRequest(existingText: "")),
            ("captions.script", languages.captionRequest(for: take)),
            ("captions.noScript", languages.captionRequest(for: nil)),
        ]
        var fields: [Field] = []
        for ask in asks {
            fields.append(("speech.\(ask.name).request", describe(ask.request)))
            for (name, catalog) in speechCatalogs {
                let route = await SpeechLocaleResolver(catalog: catalog).resolve(ask.request, scriptText: text)
                fields.append(("speech.\(ask.name).\(name)", describe(route)))
            }
        }
        fields.append(("speech.likelySpokenLanguages", languages.likelySpokenLanguages(for: nil).map(\.rawValue).joined(separator: ",")))
        return fields
    }

    // MARK: - Agreement

    /// The agreement and address lines for the request's language code, with nothing chosen and with every choice made, for "I" and "we", as a
    /// draft says them and as a tool does (`chosenOnly`).
    private static func agreementFields(_ request: ScriptRequest) -> [Field] {
        let code = AgreementGuide.code(of: request)
        var fields: [Field] = [("agreement.code", code ?? "nil")]
        let chosen = VoiceAgreement(speaker: .feminine, group: .masculine, address: .formal)
        for (name, agreement) in [("none", nil), ("chosen", chosen)] as [(String, VoiceAgreement?)] {
            for speaksAs in SpeaksAs.allCases {
                for chosenOnly in [false, true] {
                    let lines = AgreementGuide.lines(for: agreement, speaksAs: speaksAs, language: code, chosenOnly: chosenOnly)
                    fields.append(("agreement.\(name).\(speaksAs.rawValue).\(chosenOnly ? "tool" : "draft")", lines.joined(separator: "\n")))
                }
            }
        }
        return fields
    }

    // MARK: - Descriptions

    private static func describe(_ request: ScriptRequest) -> String {
        let range = "\(Int(request.targetRange.lowerBound))...\(Int(request.targetRange.upperBound))"
        return "language=\(request.language?.rawValue ?? "nil") variant=\(request.languageVariant?.identifier(.bcp47) ?? "nil") "
            + "range=\(range) policy=\(request.durationPolicy) voice=\(request.voice == nil ? "off" : "on") rules=\(request.rules == nil ? "off" : "on")"
    }

    private static func describe(_ result: Result<AIPlan, AIPlanFailure>) -> String {
        switch result {
        case .success(let plan):
            let usable = plan.usable.map(\.rawValue).sorted().joined(separator: ",")
            let deferred = plan.deferredCloudLanguages.map { "[" + $0.map { $0.identifier(.bcp47) }.joined(separator: ",") + "]" } ?? "nil"
            return "route=\(plan.route.rawValue) usable=[\(usable)] deferredCloud=\(deferred)"
        case .failure(.unsupportedLanguage(let language)):
            return "failure=unsupportedLanguage(\(language.minimalIdentifier))"
        case .failure(let failure):
            return "failure=\(failure)"
        }
    }

    private static func describe(_ request: SpeechLanguageRequest) -> String {
        switch request {
        case .language(let language):
            "language(\(language.rawValue))"
        case .detect(let text, let systemLanguages):
            "detect(text: \(text.isEmpty ? "empty" : "\(text.count) characters"), systemLanguages: [\(systemLanguages.joined(separator: ","))])"
        }
    }

    private static func describe(_ result: Result<SpeechRoute, SpeechUnavailableReason>) -> String {
        switch result {
        case .success(let route):
            "\(route.engine) \(route.locale.identifier(.bcp47)) language=\(route.language?.rawValue ?? "nil")"
        case .failure(.unsupported(let language)):
            "unsupported(\(language.rawValue))"
        // The name is the interface's word for the language: not a contract.
        case .failure(.unsupportedDetected):
            "unsupportedDetected"
        case .failure(let reason):
            "\(reason)"
        }
    }
}
