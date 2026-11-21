//
//  IdeaLibrary.swift
//  Cue Studio
//

import Foundation

/// The ideas the app holds for each first-flight topic, in the interface language (`IdeaLibraryPack`): about forty a topic, after the handwritten
/// starters (`ThemeCatalog`). For a creator without Apple Intelligence they are what the card and Find inspiration offer; with it, what comes before
/// the model's first ideas. Read once, from the bundle, for the language the app runs in; a language without a pack has the starters alone.
nonisolated enum IdeaLibrary {
    static func resourceName(for localization: String) -> String { "IdeaLibrary-\(localization)" }

    /// The pack of the language the app runs in.
    static let current: IdeaLibraryPack? = Bundle.main.preferredLocalizations.first.flatMap { load($0) }

    /// A regional variant of the interface reads its own pack when the bundle has one (`IdeaLibrary-es-419.json`, Latin American Spanish:
    /// « video », « celular », « computadora », while `es` is Spain's « vídeo », « móvil », « ordenador »), else its language's.
    static func load(_ localization: String, bundle: Bundle = .main) -> IdeaLibraryPack? {
        if let pack = pack(named: localization, bundle: bundle) { return pack }
        // The localization without its region ("es-419" is "es"). Not rebuilt from `Locale.Language`: its script is the likely one
        // even when the identifier has none ("es-Latn").
        guard let region = Locale.Language(identifier: localization).region?.identifier,
              localization.lowercased().hasSuffix("-" + region.lowercased()) else { return nil }
        return pack(named: String(localization.dropLast(region.count + 1)), bundle: bundle)
    }

    private static func pack(named localization: String, bundle: Bundle) -> IdeaLibraryPack? {
        guard let url = bundle.url(forResource: resourceName(for: localization), withExtension: "json"),
              let data = try? Data(contentsOf: url),
              var pack = try? JSONDecoder().decode(IdeaLibraryPack.self, from: data) else { return nil }
        pack.localization = localization
        return pack
    }

    /// The pack's ideas about `niche`, in the pack's order (its angles in turn), as starters: whole briefs without the model's angle mark, so the
    /// card treats them as starters (shown once each). Like the model's ideas, a brief that runs past the card's limit is cut there
    /// (`IdeaBriefReader.cardLimit`), and the field fits its own 200 (`IdeaBrief.composerText`); the writer gets the brief the card shows.
    /// A regional variant's own pack writes its briefs in that variant (`pt-PT`, `es-MX` for `es-419`'s), the others in the pack's language.
    static func ideas(for niche: Niche, in pack: IdeaLibraryPack? = current) -> [ThemeIdea] {
        guard let pack else { return [] }
        let variant = CueLanguage.allCases.first { $0.isRegionalVariant && $0.interfaceLocalization == pack.localization }
        let language = (variant?.locale.language ?? Locale.Language(identifier: pack.language)).minimalIdentifier
        return pack.ideas.compactMap { entry -> ThemeIdea? in
            guard entry.topic == niche.rawValue, let angle = IdeaAngle(rawValue: entry.angle) else { return nil }
            let length: ScriptLength = [.story, .dayInLife, .comparison].contains(angle) ? .minutes2 : .minute1
            var idea = ThemeIdea(title: entry.title, kind: angle.kind, length: length, niche: niche)
            idea.brief = IdeaBrief(
                subject: entry.title, angle: entry.pointOfView, openingLine: entry.openingLine, language: language, angleKind: angle.rawValue,
                topicKey: niche.rawValue, topic: niche.promptName
            ).fitted(to: IdeaBriefReader.cardLimit)
            idea.title = idea.brief?.subject ?? entry.title
            return idea
        }
    }
}
