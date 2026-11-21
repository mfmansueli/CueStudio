//
//  CueLanguage.swift
//  Cue Studio
//

import Foundation

/// A language Cue works in. One list for everything language-aware: the interface, Voice Following,
/// scripts, captions, translation and AI writing. No other type keeps its own list of languages or
/// locale identifiers.
///
/// The raw value is the script and speech locale (BCP 47), so a script saved as `"pt-BR"` reads the
/// same everywhere.
///
/// Four languages have a regional variant of their own (`isRegionalVariant`), declared right after the language it is a variant of
/// (`base`), so pickers list it below it and `allCases.first` of a language code is the language: en-GB, es-MX, pt-PT and fr-CA. A
/// variant is a language as far as a script is concerned (its own prompts, spelling and recognizer); where Cue means the language
/// whatever its region (a pace, "not in English", a voice), it reads `base`.
nonisolated enum CueLanguage: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case english = "en-US"
    case englishUK = "en-GB"
    case spanish = "es-ES"
    case spanishMexico = "es-MX"
    case portugueseBrazil = "pt-BR"
    case portuguesePortugal = "pt-PT"
    case french = "fr-FR"
    case frenchCanada = "fr-CA"
    case german = "de-DE"
    case italian = "it-IT"
    case japanese = "ja-JP"
    case korean = "ko-KR"
    case chineseSimplified = "zh-CN"
    case hindi = "hi-IN"
    case indonesian = "id-ID"
    case arabic = "ar-SA"
    case turkish = "tr-TR"
    case thai = "th-TH"
    case vietnamese = "vi-VN"
    case chineseTraditional = "zh-TW"
    case dutch = "nl-NL"
    case swedish = "sv-SE"
    case danish = "da-DK"
    case norwegian = "nb-NO"

    var id: String { rawValue }

    // MARK: - Regional variants

    /// The language this is a variant of (English for en-GB), itself for the other twenty.
    var base: CueLanguage {
        switch self {
        case .englishUK: .english
        case .spanishMexico: .spanish
        case .portuguesePortugal: .portugueseBrazil
        case .frenchCanada: .french
        default: self
        }
    }

    /// A regional variant of another of Cue's languages (en-GB, es-MX, pt-PT, fr-CA).
    var isRegionalVariant: Bool { base != self }

    /// The twenty languages, without their regional variants.
    static var bases: [CueLanguage] { allCases.filter { !$0.isRegionalVariant } }

    // MARK: - Identifiers

    /// The locale of content in this language: scripts, captions, AI writing.
    var localeIdentifier: String { rawValue }

    var locale: Locale { Locale(identifier: localeIdentifier) }

    /// The locale Apple's speech recognition is asked for. These are the identifiers the Speech
    /// framework lists (`SpeechTranscriber` / `DictationTranscriber`); whether one is available
    /// on a given device is always asked at runtime (`SpeechLocaleResolver`).
    var speechLocale: Locale { locale }

    /// The `.lproj` the interface uses: the String Catalogs' language. Portuguese is `pt`, not `pt-BR`, so an
    /// iPhone in Portuguese (Portugal) with English second still gets Cue in Portuguese: iOS prefers English over
    /// a localization whose region doesn't match (LOCALIZATION.md, "Regional variants"). Mexico's interface is
    /// Latin America's, `es-419`; the content and speech locale stays `es-MX`.
    var interfaceLocalization: String {
        switch self {
        case .english: "en"
        case .englishUK: "en-GB"
        case .spanish: "es"
        case .spanishMexico: "es-419"
        case .portugueseBrazil: "pt"
        case .portuguesePortugal: "pt-PT"
        case .french: "fr"
        case .frenchCanada: "fr-CA"
        case .german: "de"
        case .italian: "it"
        case .japanese: "ja"
        case .korean: "ko"
        case .chineseSimplified: "zh-Hans"
        case .hindi: "hi"
        case .indonesian: "id"
        case .arabic: "ar"
        case .turkish: "tr"
        case .thai: "th"
        case .vietnamese: "vi"
        case .chineseTraditional: "zh-Hant"
        case .dutch: "nl"
        case .swedish: "sv"
        case .danish: "da"
        case .norwegian: "nb"
        }
    }

    /// ISO 639 code ("pt", "zh"), for matching a detected or preferred language.
    var languageCode: String {
        String(rawValue.prefix { $0 != "-" })
    }

    // MARK: - Names

    /// The language's name in itself, as language pickers show it ("Português (Brasil)").
    /// Never translated. A language with a regional variant names its region, so the two read apart in a list ("English (United
    /// States)" above "English (United Kingdom)"); the AI's names (`englishName`) keep the language alone.
    var nativeName: String {
        switch self {
        case .english: "English (United States)"
        case .englishUK: "English (United Kingdom)"
        case .spanish: "Español (España)"
        case .spanishMexico: "Español (México)"
        case .portugueseBrazil: "Português (Brasil)"
        case .portuguesePortugal: "Português (Portugal)"
        case .french: "Français (France)"
        case .frenchCanada: "Français (Canada)"
        case .german: "Deutsch"
        case .italian: "Italiano"
        case .japanese: "日本語"
        case .korean: "한국어"
        case .chineseSimplified: "简体中文"
        case .hindi: "हिन्दी"
        case .indonesian: "Bahasa Indonesia"
        case .arabic: "العربية"
        case .turkish: "Türkçe"
        case .thai: "ไทย"
        case .vietnamese: "Tiếng Việt"
        case .chineseTraditional: "繁體中文"
        case .dutch: "Nederlands"
        case .swedish: "Svenska"
        case .danish: "Dansk"
        case .norwegian: "Norsk bokmål"
        }
    }

    /// The language's name in the interface language ("Portuguese (Brazil)" in English,
    /// "Portugiesisch (Brasilien)" in German). Foundation names every language in every language.
    var localizedName: String {
        name(in: InterfaceLocale.current ?? .current)
    }

    /// The name in English, for AI instructions ("Write the script in Portuguese (Brazil).").
    var englishName: String {
        name(in: Locale(identifier: "en"))
    }

    func name(in locale: Locale) -> String {
        // Portuguese keeps its region in names ("Portuguese (Brazil)"): scripts, speech and AI are pt-BR even
        // though the interface localization is plain `pt`. A regional variant is named by its own region
        // ("Spanish (Mexico)", not Latin America's `es-419`).
        let identifier = self == .portugueseBrazil || isRegionalVariant ? localeIdentifier : interfaceLocalization
        let name = locale.localizedString(forIdentifier: identifier) ?? nativeName
        // Some languages write language names in lowercase ("portugués"); a list item starts upper.
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

    // MARK: - Writing

    /// Read and laid out right to left (the interface mirrors, scripts align right).
    var isRightToLeft: Bool { self == .arabic }

    /// Written without spaces between words, so words are found by a dictionary (`WordSegmenter`)
    /// rather than by whitespace.
    var writesWithoutSpaces: Bool {
        switch self {
        case .japanese, .chineseSimplified, .chineseTraditional, .thai: true
        default: false
        }
    }

    /// Chinese is one language in two writing systems; speech, detection and translation tell them apart.
    var isChinese: Bool { self == .chineseSimplified || self == .chineseTraditional }

    /// How Natural Language and Translation name this Chinese writing system; nil for other languages.
    var chineseScriptIdentifier: String? {
        switch self {
        case .chineseSimplified: "zh-Hans"
        case .chineseTraditional: "zh-Hant"
        default: nil
        }
    }

    // MARK: - Matching

    /// The language for a language code ("pt", "pt-PT", "zh-Hans"…), or nil when Cue doesn't offer it.
    static func matching(languageCode code: String) -> CueLanguage? {
        matching(language: Locale.Language(identifier: code))
    }

    /// The language for a `Locale.Language`, keeping the writing system where a language has two:
    /// Chinese is Traditional by script or region (zh-Hant, zh-TW, zh-HK, zh-MO), Simplified otherwise. A
    /// regional variant Cue has only for its own region ("pt-PT", "en-GB"); the language for any other
    /// region or none ("pt", "pt-AO", "es-419", "en-AU"). Natural Language never names a region, so a
    /// language read from a text is always the language.
    static func matching(language: Locale.Language) -> CueLanguage? {
        guard let code = language.languageCode?.identifier else { return nil }
        // "no" is Norwegian in general; Cue offers Bokmål.
        if code == "no" || code == "nb" || code == "nn" { return .norwegian }
        if code == "zh" {
            let isTraditional = language.script?.identifier == "Hant" || ["TW", "HK", "MO"].contains(language.region?.identifier ?? "")
            return isTraditional ? .chineseTraditional : .chineseSimplified
        }
        let ofCode = allCases.filter { $0.languageCode == code }
        if let region = language.region, let variant = ofCode.first(where: { $0.isRegionalVariant && $0.locale.region == region }) {
            return variant
        }
        return ofCode.first
    }

    /// The interface language for an `.lproj` name ("pt", "zh-Hans"; a stored "pt-BR" is still Portuguese; "es-419" is
    /// Mexico's Spanish, the variant whose interface it is), or nil when Cue isn't translated into it.
    static func matching(interfaceLocalization localization: String) -> CueLanguage? {
        allCases.first { $0.interfaceLocalization.caseInsensitiveCompare(localization) == .orderedSame }
            ?? matching(languageCode: localization)
    }

    /// The creator's own regional variant of this language among `preferred` (the iPhone's language
    /// list, "en-GB" or "es-MX"), or nil when the list has none. Only a language the creator listed
    /// counts, never the device's country, which says nothing about the audience of a script. A
    /// variant Cue writes differently (pt-PT for pt-BR, Simplified for Traditional) is not one of this
    /// language's, unless `acceptingAnyVariant`: a language read from the text alone (Auto-detect)
    /// only says "Portuguese", and the creator's own Portuguese is as good as Cue's.
    func variant(among preferred: [String], acceptingAnyVariant: Bool = false) -> Locale? {
        for identifier in preferred {
            let locale = Locale(identifier: identifier)
            guard locale.language.languageCode?.identifier == languageCode, locale.region != nil else { continue }
            if isChinese, !accepts(locale) { continue }
            guard acceptingAnyVariant || accepts(locale) else { continue }
            return locale
        }
        return nil
    }

    /// True when `locale` is this language as written here: the same language, and for Portuguese,
    /// Chinese and the regional variants the same variant (pt-BR, not pt-PT; Simplified, not
    /// Traditional; en-GB only for en-GB). Recognition in another variant would be recognition in
    /// another language. English, Spanish and French accept any region, as they always have.
    func accepts(_ locale: Locale) -> Bool {
        guard locale.language.languageCode?.identifier == languageCode else { return false }
        if isRegionalVariant { return locale.region == self.locale.region }
        switch self {
        case .portugueseBrazil:
            return locale.region?.identifier == "BR"
        case .chineseSimplified:
            let script = locale.language.maximalIdentifier
            return locale.region?.identifier == "CN" || script.contains("Hans")
        case .chineseTraditional:
            let script = locale.language.maximalIdentifier
            return ["TW", "HK", "MO"].contains(locale.region?.identifier ?? "") || script.contains("Hant")
        case .norwegian:
            return ["nb", "no"].contains(locale.language.languageCode?.identifier ?? "")
        default:
            return true
        }
    }
}
