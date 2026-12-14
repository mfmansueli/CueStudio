//
//  ScriptPromptBuilder+Language.swift
//  Cue Studio
//

import Foundation

/// How the model is told the language: named in English, with the creator's regional variant where there is one, and Apple's own phrase for the
/// person's locale.
nonisolated extension ScriptPromptBuilder {
    /// Which language to write in, named in English so the rule reads the same whatever the
    /// interface language is.
    static func languageRule(_ language: CueLanguage, variant: Locale? = nil) -> String {
        "Write the title and every block in \(languageName(language, variant: variant))."
    }

    /// For a language other than English the instructions themselves are in English, and a catchphrase in the
    /// voice may be too: the model has answered in English (measured: a Japanese idea, an English "Hey fam").
    static func languageInsistence(_ language: CueLanguage, variant: Locale? = nil) -> String {
        let name = languageName(language, variant: variant)
        return "The script is in \(name), not in English: write it in \(name) even though these instructions are in English. "
            + "The creator's catchphrases stay as they are, as does any wording explicitly requested verbatim."
    }

    /// The stage-cue line of a script's instructions. On the device a script in a language other than English is asked for a few cues in that
    /// language, with the Cues panel's names in it as examples (`ScriptCue`, which the page draws as chips with their symbol): told `cueHint`,
    /// with English examples here and in `ScriptDraft`'s schema, the small model wrote about one cue a sentence, most of them in English in
    /// Portuguese and Spanish scripts ([pause], [look at camera], [confident]) and others made up ([suporte], [controle]), where LOCALIZATION.md
    /// has cues in the script's language. English, a request with no language and Private Cloud Compute, whose cues were already in the script's
    /// language and about one a script, keep `cueHint`.
    static func cueHint(for request: ScriptRequest) -> String {
        guard request.modelRoute != .privateCloud, let language = request.language, language.base != .english else { return cueHint }
        let examples = [ScriptCue.pause, .smile, .lookAtCamera].map { "[\($0.name(in: language))]" }
        return "Add a few short stage cues in square brackets, in \(languageName(language, variant: request.languageVariant)), only where a pause "
            + "or a look really helps, like \(examples[0]), \(examples[1]) or \(examples[2]). Never put spoken words inside brackets."
    }

    /// Whether a script in a regional variant is told the person's locale (`regionalLocale`). Measured on an iPhone with it and without it
    /// (`ScriptQualityDeviceTests`, `TEST_RUNNER_CUE_QUALITY_LOCALE_PHRASE=off`); never a setting.
    nonisolated(unsafe) static var tellsVariantLocale = true

    /// The regional variant a script is written in, when it is one: a variant the creator picked (pt-PT), or the one Auto-detect found in the
    /// iPhone's list that isn't the language as Cue writes it (en-GB for English, es-AR for Spanish); nil for pt-BR, es-ES, en-US, fr-FR and
    /// the rest of the twenty.
    static func regionalLocale(of language: CueLanguage, variant: Locale?) -> Locale? {
        if language.isRegionalVariant { return language.locale }
        guard let variant, variant.identifier(.bcp47) != language.locale.identifier(.bcp47) else { return nil }
        return variant
    }

    /// "English (United Kingdom)" for the creator's own variant, "English" for the language Cue offers.
    static func languageName(_ language: CueLanguage, variant: Locale? = nil) -> String {
        guard let variant, let name = Locale(identifier: "en").localizedString(forIdentifier: variant.identifier) else {
            return language.englishName
        }
        return name
    }

    /// Apple's exact phrase for the person's locale, first in the instructions: it comes from the model's training and lowers hallucinations outside
    /// U.S. English ("Supporting languages and locales with Foundation Models"). None for U.S. English.
    static func localePhrase(_ language: CueLanguage) -> String? {
        language == .english ? nil : localePhrase(of: language.locale)
    }

    /// "The person's locale is pt_PT."
    static func localePhrase(of locale: Locale) -> String {
        "The person's locale is \(locale.identifier(.icu))."
    }

    /// The language to answer in, as Apple words it, and how: as its speakers write it, never translated from English.
    /// - Parameter locale: where the ideas are for, when it isn't the language's own (`ideasRegion`).
    static func nativeAnswerRule(_ language: CueLanguage, locale: Locale? = nil) -> String {
        let name = ideasLanguageName(language, locale: locale)
        let culture = country(of: language, locale: locale).map { " and other cultural contexts of \($0)" } ?? ""
        return "You MUST respond in \(name) and be mindful of \(name) spelling, vocabulary, entities\(culture). Write everything the way a native "
            + "speaker would, never as a word-for-word translation of English."
    }

    /// The country of the language's region, named in English: `locale`'s when ideas are for another one (none for the language alone).
    static func country(of language: CueLanguage, locale: Locale? = nil) -> String? {
        let region = ideasRegion(language, locale).map(\.language.region) ?? language.locale.region
        return region.flatMap { Locale(identifier: "en").localizedString(forRegionCode: $0.identifier) }
    }

    // MARK: - Where ideas are for

    /// The locale ideas are for (`IdeaLocale`), when it isn't `language`'s own: a regional interface's (es-AR, es-MX, en-GB), or the language
    /// alone ("es") where the model doesn't write the creator's. Nil reads as the language's own: the twenty languages are told what they always were.
    static func ideasRegion(_ language: CueLanguage, _ locale: Locale?) -> Locale? {
        guard let locale, locale.identifier(.bcp47) != language.locale.identifier(.bcp47) else { return nil }
        return locale
    }

    /// Apple's locale phrase for ideas for `locale`: none for the language alone, the language's own otherwise (`localePhrase(_:)`).
    static func localePhrase(_ language: CueLanguage, locale: Locale?) -> String? {
        guard let other = ideasRegion(language, locale) else { return localePhrase(language) }
        return other.language.region == nil ? nil : localePhrase(of: other)
    }

    /// The language as ideas for `locale` are written in it: "Spanish (Argentina)", or "Spanish" for the language alone or its own locale.
    static func ideasLanguageName(_ language: CueLanguage, locale: Locale?) -> String {
        guard let other = ideasRegion(language, locale), other.language.region != nil else { return language.englishName }
        return languageName(language, variant: other)
    }

    /// Whether ideas for `locale` are told how to answer (`nativeAnswerRule`): every language but U.S. English, and English for another country.
    static func asksNativeAnswer(_ language: CueLanguage, locale: Locale?) -> Bool {
        language != .english || ideasRegion(language, locale)?.language.region != nil
    }
}
