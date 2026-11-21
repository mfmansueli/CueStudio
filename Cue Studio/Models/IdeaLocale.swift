//
//  IdeaLocale.swift
//  Cue Studio
//

import Foundation

/// Where the creator's ideas are for (Find inspiration, the card, the ingredients Private Cloud Compute writes): the country their locale phrase
/// and their "people in …" name. The ideas are in the interface's language (`LanguageService.ideasLanguage`); a regional interface (es-419,
/// pt-PT, en-GB, fr-CA) stands for a language, not a country, so its ideas are for the creator's own variant of it in the iPhone's list (es-AR
/// on an Argentinian iPhone, "Argentina"), else for the variant's own (es-MX). Never for the base's country: an es-419 interface never gets
/// Spain's ideas. A base interface's ideas are for its own locale, as they always were.
nonisolated enum IdeaLocale {
    static func resolve(interface: CueLanguage, systemLanguages: [String]) -> Locale {
        guard interface.isRegionalVariant else { return interface.locale }
        let baseRegion = interface.base.locale.region
        let own = systemLanguages.filter { Locale(identifier: $0).region != baseRegion }
        return interface.variant(among: own, acceptingAnyVariant: true) ?? interface.locale
    }

    /// The locale written without its country (`es`), for a model that doesn't write the creator's (D9): the ideas are then in the language, for no
    /// country in particular, never for the base's.
    static func languageOnly(_ locale: Locale) -> Locale {
        Locale(identifier: locale.language.languageCode?.identifier ?? locale.identifier)
    }
}
