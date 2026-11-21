//
//  QualityProfiles.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The creators the script-quality measurement writes for (`ScriptQualityDeviceTests`), one per language the owner reads (English, Brazilian
/// Portuguese, Spanish; French too, outside `all`, for the locale contract; and one per regional variant, `variants`), each with My Cue Voice
/// answered in full (every question, imported writing, a pasted example, an approved script) and half-way (the essentials a creator answers in
/// the first minute), so a change is judged on what both kinds of creator get. Invented, not any real creator.
nonisolated struct QualityProfile: Sendable, CustomTestStringConvertible {
    /// How much of My Cue Voice is answered: everything, the essentials, or the voice off.
    enum Condition: String, CaseIterable, Codable, Sendable {
        case full, half, none
    }

    let language: CueLanguage
    let full: CreatorProfile
    let half: CreatorProfile
    /// Two free ideas (one that promises a number of things) and a Find inspiration brief, in the language.
    let ideas: [String]
    let brief: IdeaBrief
    /// What the creator noted lately (their Logbook): the ideas grow from it.
    let notes: [String]

    var testDescription: String { language.rawValue }

    func profile(_ condition: Condition) -> CreatorProfile {
        switch condition {
        case .full: full
        case .half: half
        case .none: { var plain = half; plain.usesVoiceInAI = false; return plain }()
        }
    }

    /// The ideas the run writes: the two free ones, then the brief as "Start with it" puts it in the composer.
    var cases: [(idea: String, brief: IdeaBrief?)] {
        ideas.map { ($0, nil) } + [(brief.composerText, brief)]
    }
}

nonisolated enum QualityProfiles {
    static let all = [english, portuguese, spanish]

    /// The regional variants Cue offers, each a creator of that country (`TEST_RUNNER_CUE_QUALITY_LANGUAGES=pt-PT,es-MX,en-GB,fr-CA`): the iPhone
    /// and the interface in the variant, the script on Auto-detect, as most creators leave it.
    static let variants = [portuguesePortugal, spanishMexico, englishUK, frenchCanada]

    /// Every creator the device measurement can write for (`ScriptQualityDeviceTests`).
    static let measured = all + [french] + variants

    // MARK: - English: a fitness coach

    static let english = QualityProfile(
        language: .english,
        full: complete(
            CreatorProfile(
                niches: [.fitness, .wellness], phrases: ["Okay, real talk."], role: .expert, sounds: [.energetic, .confident],
                confirmedVoiceSteps: [.audience, .tone], openings: ["Question"], endings: ["Save this"], formats: [.list, .tutorial],
                style: VoiceDelivery(energy: .high, sentences: .short, words: .plain, swearing: .never), avoid: ["Hype words", "Medical claims"],
                reach: VoiceReach(platforms: [.tiktok, .reels], length: .thirtyToSixty, humor: .little), audienceLevel: .new,
                examples: [VoiceExample(text: "You don't need a gym to get strong. You need a plan you can repeat. Twenty minutes, a mat, and two dumbbells. Try it this week and tell me how it feels.")],
                customTags: ["no-equipment workouts"], topicDetails: ["fitness": ["Home workouts", "Mobility"]], audienceGroup: .youngAdults,
                watchReasons: [.learn, .solveProblem], contentGoals: [.teach, .grow], credential: "certified personal trainer", speaksAs: .i,
                approvedSamples: [VoiceExample(text: "Is your back sore after leg day? Okay, real talk. You're skipping the hinge. Push your hips back, keep your chest proud, and go slow. Do ten of these before every workout. Save this for leg day.", source: "My scripts")]
            ),
            writing: WritingSamples.maya
        ),
        half: CreatorProfile(
            niches: [.fitness], phrases: ["Okay, real talk."], role: .expert, sounds: [.energetic], confirmedVoiceSteps: [.audience, .tone],
            style: VoiceDelivery(sentences: .short)
        ),
        ideas: ["3 mistakes that ruin your home workouts", "Why rest days make you stronger"],
        brief: IdeaBrief(
            subject: "The warm-up most people skip", angle: "Show a five-minute warm-up anyone can do at home.",
            openingLine: "Your workout starts before the first squat.", language: "en", angleKind: IdeaAngle.tutorial.rawValue, topicKey: "fitness"
        ),
        notes: ["Mobility routine for people who sit all day", "Why I stopped doing cardio first"]
    )

    // MARK: - Brazilian Portuguese: a beauty creator

    static let portuguese = QualityProfile(
        language: .portugueseBrazil,
        full: complete(
            CreatorProfile(
                niches: [.beauty], phrases: ["Fala, galera!"], role: .personal, sounds: [.casual, .funny], confirmedVoiceSteps: [.audience, .tone],
                openings: ["Mistake to avoid"], endings: ["Comment your answer"], formats: [.list],
                style: VoiceDelivery(energy: .high, sentences: .short, words: .someSlang, swearing: .never), avoid: ["Medical claims", "Clickbait"],
                reach: VoiceReach(platforms: [.tiktok], length: .thirtyToSixty, humor: .little), audienceLevel: .some,
                examples: [VoiceExample(text: "Fala, galera! Sabe aquele corretivo que craquela? Tipo, o problema é a quantidade. Usa só um pontinho e espalha com o dedo. Me conta se mudou!")],
                topicDetails: ["beauty": ["Skincare barato", "Maquiagem rápida"]], audienceGroup: .youngAdults, watchReasons: [.learn, .decideToBuy],
                contentGoals: [.grow, .entertain], speaksAs: .i,
                approvedSamples: [VoiceExample(text: "Fala, galera! Você tá lavando o rosto errado. Tipo, água quente demais resseca tudo. Usa água morna, sabonete suave e seca sem esfregar. Comenta aqui se você fazia isso!", source: "My scripts")]
            ),
            writing: WritingSamples.rafa
        ),
        half: CreatorProfile(
            niches: [.beauty], phrases: ["Fala, galera!"], role: .personal, sounds: [.casual], confirmedVoiceSteps: [.audience, .tone]
        ),
        ideas: ["3 erros que estragam sua pele de manhã", "Por que protetor solar barato também funciona"],
        brief: IdeaBrief(
            subject: "A maquiagem de 5 minutos para o dia a dia", angle: "Mostre uma maquiagem completa em cinco passos rápidos.",
            openingLine: "Dá pra ficar pronta em cinco minutos, sério.", language: "pt", angleKind: IdeaAngle.tutorial.rawValue, topicKey: "beauty"
        ),
        notes: ["Rotina de skincare com três produtos de farmácia", "Batom que dura o dia inteiro existe?"]
    )

    // MARK: - Spanish: a small ceramics shop that speaks as a team

    static let spanish = QualityProfile(
        language: .spanish,
        full: complete(
            CreatorProfile(
                niches: [.business], customTopics: ["Cerámica artesanal"], phrases: ["Hola, familia."], role: .business, sounds: [.warmCalm, .casual],
                confirmedVoiceSteps: [.audience, .tone], openings: ["Story opener"], endings: ["Follow for more"], formats: [.story, .tutorial],
                style: VoiceDelivery(energy: .balanced, sentences: .mixed, words: .plain, swearing: .never), avoid: ["Hype words"],
                reach: VoiceReach(platforms: [.reels], length: .thirtyToSixty, humor: .noHumor), audienceLevel: .new,
                examples: [VoiceExample(text: "Hola, familia. Cada taza que sale de nuestro taller pasa por nuestras manos tres veces. Nosotros la tornamos, la esmaltamos y la revisamos antes de enviarla.")],
                topicDetails: ["Cerámica artesanal": ["Tazas", "Esmaltes"]], audienceGroup: .localCommunity,
                watchReasons: [.getInspired, .decideToBuy], contentGoals: [.sell, .community], speaksAs: .we,
                approvedSamples: [VoiceExample(text: "Hola, familia. Hoy les contamos por qué nuestras tazas tardan dos semanas. Nosotros dejamos secar cada pieza despacio, porque si la apuramos, se agrieta en el horno. Síguenos para ver el proceso completo.", source: "My scripts")]
            ),
            writing: WritingSamples.lucia
        ),
        half: CreatorProfile(
            customTopics: ["Cerámica artesanal"], phrases: ["Hola, familia."], role: .business, sounds: [.warmCalm],
            confirmedVoiceSteps: [.audience, .tone], speaksAs: .we
        ),
        ideas: ["Tres errores al abrir una tienda pequeña", "Por qué hacemos cada pieza a mano"],
        brief: IdeaBrief(
            subject: "Cómo elegir una taza que dure años", angle: "Explica tres señales de una taza de cerámica bien hecha.",
            openingLine: "No todas las tazas de cerámica son iguales.", language: "es", angleKind: IdeaAngle.tutorial.rawValue, topicKey: "Cerámica artesanal"
        ),
        notes: ["Clientes que piden tazas personalizadas", "El esmalte azul que siempre se agota"]
    )

    // MARK: - French: a home cook against food waste (outside `all`: the measurement runs the owner's three; the locale contract has it)

    static let french = QualityProfile(
        language: .french,
        full: complete(
            CreatorProfile(
                niches: [.food], phrases: ["Salut tout le monde !"], role: .personal, sounds: [.warmCalm, .funny], confirmedVoiceSteps: [.audience, .tone],
                openings: ["Question"], endings: ["Comment your answer"], formats: [.tutorial, .list],
                style: VoiceDelivery(energy: .balanced, sentences: .short, words: .plain, swearing: .never), avoid: ["Clickbait"],
                reach: VoiceReach(platforms: [.reels, .tiktok], length: .thirtyToSixty, humor: .little), audienceLevel: .some,
                examples: [VoiceExample(text: "Salut tout le monde ! Vous jetez votre pain rassis ? Moi, j'en fais du pain perdu en dix minutes. Un œuf, un peu de lait, une poêle chaude, et c'est prêt.")],
                topicDetails: ["food": ["Cuisine anti-gaspi", "Recettes rapides"]], audienceGroup: .youngAdults, watchReasons: [.learn, .solveProblem],
                contentGoals: [.teach, .community], speaksAs: .i,
                approvedSamples: [VoiceExample(text: "Salut tout le monde ! Votre omelette colle toujours ? Le secret, c'est le feu doux. On bat les œufs, on verse, et on ne touche à rien pendant une minute. Dites-moi en commentaire si ça a marché !", source: "My scripts")]
            ),
            writing: WritingSamples.camille
        ),
        half: CreatorProfile(
            niches: [.food], phrases: ["Salut tout le monde !"], role: .personal, sounds: [.warmCalm], confirmedVoiceSteps: [.audience, .tone]
        ),
        ideas: ["3 erreurs qui gâchent vos restes de riz", "Pourquoi je ne jette plus jamais le pain rassis"],
        brief: IdeaBrief(
            subject: "Le frigo vide du dimanche soir", angle: "Montrez un dîner complet avec ce qui reste dans le frigo.",
            openingLine: "Dimanche soir, frigo presque vide, et pourtant on va bien manger.", language: "fr", angleKind: IdeaAngle.tutorial.rawValue,
            topicKey: "food"
        ),
        notes: ["Recettes avec les fanes de carottes", "Combien de temps se garde une soupe maison ?"]
    )

    // MARK: - European Portuguese: a beauty creator in Lisbon who says "tu" (written natively, not adapted from Brazil's)

    static let portuguesePortugal = QualityProfile(
        language: .portuguesePortugal,
        full: complete(
            CreatorProfile(
                niches: [.beauty], phrases: ["Olá, malta!"], role: .personal, sounds: [.casual, .funny], confirmedVoiceSteps: [.audience, .tone],
                openings: ["Mistake to avoid"], endings: ["Comment your answer"], formats: [.list],
                style: VoiceDelivery(energy: .high, sentences: .short, words: .someSlang, swearing: .never), avoid: ["Medical claims", "Clickbait"],
                reach: VoiceReach(platforms: [.tiktok], length: .thirtyToSixty, humor: .little), audienceLevel: .some,
                examples: [VoiceExample(text: "Olá, malta! Sabes aquele corretor que estala ao fim de uma hora? O problema é a quantidade. Usa só um bocadinho e espalha com o dedo. Depois conta-me se mudou alguma coisa!")],
                topicDetails: ["beauty": ["Cuidados de pele baratos", "Maquilhagem rápida"]], audienceGroup: .youngAdults,
                watchReasons: [.learn, .decideToBuy], contentGoals: [.grow, .entertain], speaksAs: .i,
                approvedSamples: [VoiceExample(text: "Olá, malta! Estás a lavar a cara mal. A água demasiado quente seca a pele toda. Usa água morna, um gel de limpeza suave e seca sem esfregar. Comenta aqui se também fazias isto!", source: "My scripts")]
            ),
            writing: WritingSamples.ines
        ),
        half: CreatorProfile(
            niches: [.beauty], phrases: ["Olá, malta!"], role: .personal, sounds: [.casual], confirmedVoiceSteps: [.audience, .tone]
        ),
        ideas: ["3 erros que estragam a tua pele de manhã", "Porque é que o protetor solar barato também funciona"],
        brief: IdeaBrief(
            subject: "A maquilhagem de 5 minutos para o dia a dia", angle: "Mostra uma maquilhagem completa em cinco passos rápidos.",
            openingLine: "Dá para ficares pronta em cinco minutos, a sério.", language: "pt-PT", angleKind: IdeaAngle.tutorial.rawValue,
            topicKey: "beauty"
        ),
        notes: ["Rotina de cuidados de pele com três produtos da farmácia", "Existe batom que dure o dia todo?"]
    )

    // MARK: - Mexican Spanish: the ceramics shop as a Mexican workshop (the voice already speaks to "ustedes")

    static let spanishMexico = QualityProfile(
        language: .spanishMexico, full: spanish.full, half: spanish.half,
        ideas: ["Tres errores al abrir un negocio chiquito", "Por qué hacemos cada pieza a mano en el taller"],
        brief: IdeaBrief(
            subject: "Cómo escoger una taza que te dure años", angle: "Explica tres señales de una taza de barro bien hecha.",
            openingLine: "No todas las tazas de barro son iguales.", language: "es-MX", angleKind: IdeaAngle.tutorial.rawValue,
            topicKey: "Cerámica artesanal"
        ),
        notes: ["Clientes que piden tazas personalizadas para regalar", "El esmalte azul que siempre se nos acaba"]
    )

    // MARK: - British English: the fitness coach in the UK

    static let englishUK = QualityProfile(
        language: .englishUK, full: english.full, half: english.half,
        ideas: ["3 mistakes that ruin your workouts at home", "My favourite stretch after a day at the desk"],
        brief: IdeaBrief(
            subject: "The warm-up most people skip", angle: "Show a five-minute warm-up anyone can do in their living room.",
            openingLine: "Your workout starts before the first squat.", language: "en-GB", angleKind: IdeaAngle.tutorial.rawValue, topicKey: "fitness"
        ),
        notes: ["Mobility routine for people who sit at a desk all day", "Why I stopped doing cardio first"]
    )

    // MARK: - Canadian French: the home cook in Quebec

    static let frenchCanada = QualityProfile(
        language: .frenchCanada, full: french.full, half: french.half,
        ideas: ["3 erreurs qui gâchent vos restants de riz", "Pourquoi je ne jette plus jamais mon pain sec"],
        brief: IdeaBrief(
            subject: "Le frigo vide du dimanche soir", angle: "Montrez un souper complet avec ce qui reste dans le frigo.",
            openingLine: "Dimanche soir, le frigo est presque vide, et on va quand même bien souper.", language: "fr-CA",
            angleKind: IdeaAngle.tutorial.rawValue, topicKey: "food"
        ),
        notes: ["Recettes avec les fanes de carottes", "Combien de temps se garde une soupe maison au congélateur?"]
    )

    /// The profile with the creator's writing imported ("Import my writing"): the excerpts and the measured habits.
    private static func complete(_ profile: CreatorProfile, writing: [String]) -> CreatorProfile {
        var profile = profile
        let analysis = WritingAnalyzer.analyze(writing.map { WritingPiece(text: $0) })
        profile.excerpts = Array(analysis.excerpts.prefix(VoiceExcerpt.limit))
        profile.fingerprint = analysis.fingerprint
        return profile
    }
}
