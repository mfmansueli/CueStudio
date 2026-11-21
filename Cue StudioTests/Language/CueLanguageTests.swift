//
//  CueLanguageTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("CueLanguage")
struct CueLanguageTests {
    /// The twenty languages, each regional variant right after its language (the pickers' order). The old IDs never change.
    @Test func offersTheTwentyLanguagesAndFourRegionalVariants() {
        #expect(CueLanguage.allCases.map(\.rawValue) == [
            "en-US", "en-GB", "es-ES", "es-MX", "pt-BR", "pt-PT", "fr-FR", "fr-CA", "de-DE", "it-IT", "ja-JP", "ko-KR",
            "zh-CN", "hi-IN", "id-ID", "ar-SA", "tr-TR", "th-TH", "vi-VN", "zh-TW", "nl-NL", "sv-SE", "da-DK", "nb-NO",
        ])
        #expect(CueLanguage.bases.map(\.rawValue) == [
            "en-US", "es-ES", "pt-BR", "fr-FR", "de-DE", "it-IT", "ja-JP", "ko-KR",
            "zh-CN", "hi-IN", "id-ID", "ar-SA", "tr-TR", "th-TH", "vi-VN", "zh-TW", "nl-NL", "sv-SE", "da-DK", "nb-NO",
        ])
    }

    @Test func eachVariantIsALanguageOfItsBaseAndComesRightAfterIt() {
        let variants: [(CueLanguage, CueLanguage)] = [
            (.englishUK, .english), (.spanishMexico, .spanish), (.portuguesePortugal, .portugueseBrazil), (.frenchCanada, .french),
        ]
        for (variant, base) in variants {
            #expect(variant.base == base && variant.isRegionalVariant)
            #expect(!base.isRegionalVariant && base.base == base)
            #expect(variant.languageCode == base.languageCode)
            #expect(CueLanguage.allCases.firstIndex(of: variant) == CueLanguage.allCases.firstIndex(of: base).map { $0 + 1 })
        }
        #expect(CueLanguage.allCases.filter(\.isRegionalVariant) == variants.map(\.0))
    }

    @Test func eachLanguageHasItsOwnIdentifiers() {
        let languages = CueLanguage.allCases
        #expect(Set(languages.map(\.interfaceLocalization)).count == languages.count)
        #expect(Set(languages.map(\.nativeName)).count == languages.count)
        // Simplified and Traditional Chinese share the ISO code "zh"; every other language has its own, which its variant shares.
        #expect(Set(CueLanguage.bases.map(\.languageCode)).count == CueLanguage.bases.count - 1)
        #expect(Set(languages.map(\.languageCode)) == Set(CueLanguage.bases.map(\.languageCode)))
    }

    /// The `.lproj` names match the String Catalogs' languages; Mexico's interface is Latin America's.
    @Test func interfaceLocalizationsAreTheCatalogLanguages() {
        #expect(CueLanguage.allCases.map(\.interfaceLocalization) == [
            "en", "en-GB", "es", "es-419", "pt", "pt-PT", "fr", "fr-CA", "de", "it", "ja", "ko", "zh-Hans", "hi", "id", "ar", "tr", "th", "vi",
            "zh-Hant", "nl", "sv", "da", "nb",
        ])
    }

    @Test func speechLocalesAreTheRegionalOnesAppleLists() {
        #expect(CueLanguage.portugueseBrazil.speechLocale.identifier(.bcp47) == "pt-BR")
        #expect(CueLanguage.chineseSimplified.speechLocale.identifier(.bcp47) == "zh-CN")
        #expect(CueLanguage.arabic.speechLocale.identifier(.bcp47) == "ar-SA")
        // Mexico's content and speech are es-MX, though its interface is es-419.
        #expect(CueLanguage.spanishMexico.speechLocale.identifier(.bcp47) == "es-MX")
        #expect(CueLanguage.portuguesePortugal.locale.identifier(.bcp47) == "pt-PT")
        #expect(CueLanguage.englishUK.speechLocale.identifier(.bcp47) == "en-GB")
        #expect(CueLanguage.frenchCanada.speechLocale.identifier(.bcp47) == "fr-CA")
    }

    @Test func onlyArabicReadsRightToLeft() {
        #expect(CueLanguage.allCases.filter(\.isRightToLeft) == [.arabic])
    }

    @Test func japaneseChineseAndThaiAreWrittenWithoutSpaces() {
        #expect(CueLanguage.allCases.filter(\.writesWithoutSpaces) == [.japanese, .chineseSimplified, .thai, .chineseTraditional])
    }

    @Test func matchesLanguageCodesAndLocalizations() {
        #expect(CueLanguage.matching(languageCode: "pt") == .portugueseBrazil)
        #expect(CueLanguage.matching(languageCode: "pt-PT") == .portuguesePortugal)
        #expect(CueLanguage.matching(languageCode: "zh-Hans") == .chineseSimplified)
        #expect(CueLanguage.matching(languageCode: "zh-Hant") == .chineseTraditional)
        #expect(CueLanguage.matching(languageCode: "zh-TW") == .chineseTraditional)
        #expect(CueLanguage.matching(languageCode: "zh") == .chineseSimplified)
        #expect(CueLanguage.matching(languageCode: "no") == .norwegian)
        #expect(CueLanguage.matching(languageCode: "nl") == .dutch)
        #expect(CueLanguage.matching(languageCode: "ru") == nil)
        #expect(CueLanguage.matching(interfaceLocalization: "zh-Hans") == .chineseSimplified)
        #expect(CueLanguage.matching(interfaceLocalization: "pt") == .portugueseBrazil)
        #expect(CueLanguage.matching(interfaceLocalization: "pt-BR") == .portugueseBrazil)
        #expect(CueLanguage.matching(interfaceLocalization: "pt-PT") == .portuguesePortugal)
        #expect(CueLanguage.matching(interfaceLocalization: "en") == .english)
    }

    /// A variant only for its own region; the language for any other region, or none.
    @Test(arguments: [
        ("pt", CueLanguage.portugueseBrazil), ("pt-BR", .portugueseBrazil), ("pt-PT", .portuguesePortugal), ("pt-AO", .portugueseBrazil),
        ("pt-MZ", .portugueseBrazil), ("en", .english), ("en-US", .english), ("en-GB", .englishUK), ("en-AU", .english), ("en-CA", .english),
        ("es", .spanish), ("es-ES", .spanish), ("es-MX", .spanishMexico), ("es-AR", .spanish), ("es-419", .spanish), ("es-US", .spanish),
        ("fr", .french), ("fr-FR", .french), ("fr-CA", .frenchCanada), ("fr-BE", .french), ("de-AT", .german), ("zh-HK", .chineseTraditional),
    ])
    func aRegionalVariantMatchesOnlyItsOwnRegion(code: String, expected: CueLanguage) {
        #expect(CueLanguage.matching(languageCode: code) == expected, "\(code)")
    }

    /// The `.lproj` iOS picks for the interface: es-419 is Mexico's (the one variant whose interface it is), pt-PT, en-GB and fr-CA their own.
    @Test(arguments: [
        ("es-419", CueLanguage.spanishMexico), ("es", .spanish), ("en-GB", .englishUK), ("fr-CA", .frenchCanada), ("pt-PT", .portuguesePortugal),
        ("pt", .portugueseBrazil), ("fr", .french),
    ])
    func eachInterfaceLocalizationIsItsLanguage(localization: String, expected: CueLanguage) {
        #expect(CueLanguage.matching(interfaceLocalization: localization) == expected, "\(localization)")
    }

    /// Recognition in another variant would be recognition in another language.
    @Test func acceptsOnlyItsOwnVariant() {
        #expect(CueLanguage.portugueseBrazil.accepts(Locale(identifier: "pt-BR")))
        #expect(!CueLanguage.portugueseBrazil.accepts(Locale(identifier: "pt-PT")))
        #expect(CueLanguage.chineseSimplified.accepts(Locale(identifier: "zh-CN")))
        #expect(!CueLanguage.chineseSimplified.accepts(Locale(identifier: "zh-TW")))
        #expect(CueLanguage.chineseTraditional.accepts(Locale(identifier: "zh-TW")))
        #expect(!CueLanguage.chineseTraditional.accepts(Locale(identifier: "zh-CN")))
        #expect(CueLanguage.norwegian.accepts(Locale(identifier: "nb-NO")))
        #expect(!CueLanguage.chineseSimplified.accepts(Locale(identifier: "yue-CN")))
        #expect(CueLanguage.english.accepts(Locale(identifier: "en-GB")))
        #expect(!CueLanguage.english.accepts(Locale(identifier: "es-US")))
        // A regional variant is its region only; its language still takes any region, as it always has.
        #expect(CueLanguage.englishUK.accepts(Locale(identifier: "en-GB")))
        #expect(!CueLanguage.englishUK.accepts(Locale(identifier: "en-US")))
        #expect(!CueLanguage.englishUK.accepts(Locale(identifier: "en")))
        #expect(CueLanguage.portuguesePortugal.accepts(Locale(identifier: "pt-PT")))
        #expect(!CueLanguage.portuguesePortugal.accepts(Locale(identifier: "pt-BR")))
        #expect(CueLanguage.spanishMexico.accepts(Locale(identifier: "es-MX")))
        #expect(!CueLanguage.spanishMexico.accepts(Locale(identifier: "es-AR")))
        #expect(CueLanguage.frenchCanada.accepts(Locale(identifier: "fr-CA")))
        #expect(!CueLanguage.frenchCanada.accepts(Locale(identifier: "fr-FR")))
        #expect(CueLanguage.spanish.accepts(Locale(identifier: "es-MX")))
        #expect(CueLanguage.french.accepts(Locale(identifier: "fr-CA")))
    }

    @Test func namesItselfAndInOtherLanguages() {
        #expect(CueLanguage.portugueseBrazil.nativeName == "Português (Brasil)")
        #expect(CueLanguage.portugueseBrazil.name(in: Locale(identifier: "en")) == "Portuguese (Brazil)")
        #expect(CueLanguage.portugueseBrazil.englishName == "Portuguese (Brazil)")
        #expect(CueLanguage.german.name(in: Locale(identifier: "pt-BR")) == "Alemão")
        // Lowercase language names start upper in a list.
        #expect(CueLanguage.spanish.name(in: Locale(identifier: "es")) == "Español")
    }

    /// A variant is named by its region in AI instructions ("Spanish (Mexico)", not Latin America); the languages keep the names they had.
    @Test func aRegionalVariantIsNamedByItsRegion() {
        #expect(CueLanguage.englishUK.englishName == "English (United Kingdom)")
        #expect(CueLanguage.spanishMexico.englishName == "Spanish (Mexico)")
        #expect(CueLanguage.portuguesePortugal.englishName == "Portuguese (Portugal)")
        #expect(CueLanguage.frenchCanada.englishName == "French (Canada)")
        #expect(CueLanguage.english.englishName == "English")
        #expect(CueLanguage.spanish.englishName == "Spanish")
        #expect(CueLanguage.french.englishName == "French")
    }

    /// In a picker each variant sits right below its language, and both name their region; the other languages keep their name alone.
    @Test func aLanguageWithAVariantNamesItsRegionInPickers() {
        let named = CueLanguage.allCases.prefix(8).map(\.nativeName)
        #expect(named == [
            "English (United States)", "English (United Kingdom)", "Español (España)", "Español (México)",
            "Português (Brasil)", "Português (Portugal)", "Français (France)", "Français (Canada)",
        ])
        #expect(CueLanguage.allCases.dropFirst(8).allSatisfy { !$0.nativeName.contains("(") })
    }

    @Test func codableAsItsLocale() throws {
        let data = try JSONEncoder().encode([CueLanguage.portugueseBrazil])
        #expect(String(bytes: data, encoding: .utf8) == #"["pt-BR"]"#)
        #expect(try JSONDecoder().decode([CueLanguage].self, from: data) == [.portugueseBrazil])
        let variants: [CueLanguage] = [.frenchCanada, .portuguesePortugal, .englishUK, .spanishMexico]
        let saved = try JSONEncoder().encode(variants)
        #expect(String(bytes: saved, encoding: .utf8) == #"["fr-CA","pt-PT","en-GB","es-MX"]"#)
        #expect(try JSONDecoder().decode([CueLanguage].self, from: saved) == variants)
    }

    // MARK: - Regional variants

    /// The creator's own variant comes from the languages they listed, never from the device's country.
    @Test func theCreatorsVariantComesFromTheirOwnLanguageList() {
        #expect(CueLanguage.english.variant(among: ["it-IT", "en-GB"])?.identifier(.bcp47) == "en-GB")
        #expect(CueLanguage.spanish.variant(among: ["es-MX", "en-US"])?.identifier(.bcp47) == "es-MX")
        #expect(CueLanguage.english.variant(among: ["it-IT"]) == nil)
        #expect(CueLanguage.english.variant(among: []) == nil)
        // A language listed without a region has no variant to keep.
        #expect(CueLanguage.english.variant(among: ["en"]) == nil)
    }

    /// Brazilian Portuguese stays Brazilian unless the language was only read from the text.
    @Test func aVariantCueWritesDifferentlyIsOnlyKeptForALanguageReadFromText() {
        #expect(CueLanguage.portugueseBrazil.variant(among: ["pt-PT"]) == nil)
        #expect(CueLanguage.portugueseBrazil.variant(among: ["pt-PT"], acceptingAnyVariant: true)?.identifier(.bcp47) == "pt-PT")
        #expect(CueLanguage.portugueseBrazil.variant(among: ["pt-BR"])?.identifier(.bcp47) == "pt-BR")
        // A variant keeps only its own region, unless the language was read from the text.
        #expect(CueLanguage.portuguesePortugal.variant(among: ["pt-BR"]) == nil)
        #expect(CueLanguage.portuguesePortugal.variant(among: ["pt-PT"])?.identifier(.bcp47) == "pt-PT")
        #expect(CueLanguage.spanishMexico.variant(among: ["es-AR"]) == nil)
        #expect(CueLanguage.spanishMexico.variant(among: ["es-AR"], acceptingAnyVariant: true)?.identifier(.bcp47) == "es-AR")
    }

    @Test func chineseVariantsNeverCrossWritingSystems() {
        #expect(CueLanguage.chineseTraditional.variant(among: ["zh-Hans-CN", "zh-Hant-HK"])?.identifier(.bcp47) == "zh-Hant-HK")
        #expect(CueLanguage.chineseTraditional.variant(among: ["zh-Hans-CN"], acceptingAnyVariant: true) == nil)
        #expect(CueLanguage.chineseSimplified.variant(among: ["zh-Hant-TW"], acceptingAnyVariant: true) == nil)
    }

    @Test func matchesALocaleLanguageKeepingTheWritingSystem() {
        #expect(CueLanguage.matching(language: Locale.Language(identifier: "zh-Hant")) == .chineseTraditional)
        #expect(CueLanguage.matching(language: Locale.Language(identifier: "zh-Hans")) == .chineseSimplified)
        #expect(CueLanguage.matching(language: Locale.Language(identifier: "nn")) == .norwegian)
        #expect(CueLanguage.chineseTraditional.chineseScriptIdentifier == "zh-Hant")
        #expect(CueLanguage.english.chineseScriptIdentifier == nil)
    }
}
