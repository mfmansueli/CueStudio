//
//  LocalizationCatalogTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The String Catalog as the app ships it, in each of the 20 languages: every string is there, nothing
/// is left in English by mistake, and what a string asks to be filled in (`%@`, `%lld`) is what the
/// English one asks for, in the same number, so no translation can crash or drop a value.
/// Reads the compiled `.lproj` of the app the tests run in (not the project's files).
@Suite("Localization catalog")
struct LocalizationCatalogTests {
    private static let specifierPattern = #"%(?:\d+\$)?(?:l{1,2}|h{1,2}|z|q)?[@dDuUxXoOfeEgGcCsSp]"#

    private static func strings(_ localization: String) -> [String: String]? {
        guard let path = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: localization),
              let table = NSDictionary(contentsOfFile: path) as? [String: String] else { return nil }
        return table
    }

    /// The specifiers of a string, without positions: how many of which kind (`sorted`), or in the order they appear.
    private static func specifiers(in text: String, sorted: Bool = true) -> [String] {
        var found: [String] = []
        var searchRange = text.startIndex..<text.endIndex
        while let range = text.range(of: specifierPattern, options: .regularExpression, range: searchRange) {
            found.append(text[range].replacingOccurrences(of: #"\d+\$"#, with: "", options: .regularExpression))
            searchRange = range.upperBound..<text.endIndex
        }
        return sorted ? found.sorted() : found
    }

    /// An iPhone in a regional variant Cue has no localization of gets the language, not English, even with English
    /// second in its list: iOS prefers English over a localization whose region doesn't match. (pt-PT, fr-CA and en-GB
    /// have their own now: `aRegionalInterfaceOpensInItsVariant`.)
    @Test(arguments: [
        (["pt-BR", "en-BR"], "pt"), (["es-US", "en-US"], "es"), (["es-419", "en"], "es"),
        (["de-AT", "en-AT"], "de"), (["zh-HK", "en-HK"], "zh-Hant"), (["zh-Hans-SG", "en-SG"], "zh-Hans"),
        (["nn-NO", "en-NO"], "nb"), (["ar-EG", "en"], "ar"),
    ])
    func aRegionalVariantGetsItsLanguage(preferences: [String], expected: String) {
        let actual = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: preferences).first
        let language = actual.map { Locale.Language(identifier: $0) }
        let expectedLanguage = Locale.Language(identifier: expected)
        #expect(language?.languageCode == expectedLanguage.languageCode)
        #expect(language?.script == expectedLanguage.script, "regional matches must still keep the requested writing system")
    }

    /// Latin American Spanish (`es-419`) is the Spanish with only the strings Latin America says differently (Agregar,
    /// Configuración…; `tools/l10n/es-419.json`, written by `scripts/strings.py variants`). An iPhone in Spanish from
    /// Mexico, Argentina or the US gets it; one in Spanish from Spain keeps `es`.
    @Test(arguments: [
        (["es-MX", "en-MX"], "es-419"), (["es-AR", "en"], "es-419"), (["es-US", "en-US"], "es-419"), (["es-419"], "es-419"),
        (["es-ES", "en-ES"], "es"),
    ])
    func spanishFollowsTheIPhonesRegion(preferences: [String], expected: String) {
        #expect(Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: preferences).first == expected)
    }

    /// The four regional variants with words of their own (`tools/l10n/<variant>.json`, written by `scripts/strings.py variants`):
    /// the iPhone's list picks the variant, the base keeps its own countries, and a mixed list reaches the variant it names
    /// (LOCALIZATION.md, "Regional variants"). What iOS answers, measured on the Simulator, not assumed: Australian, Indian, Irish
    /// and New Zealand English get en-GB, Canadian English gets en; an iPhone in Italian with pt-PT second stays in Italian.
    @Test(arguments: [
        (["pt-PT", "en-PT"], "pt-PT"), (["pt-AO"], "pt-PT"), (["pt-MZ"], "pt-PT"), (["pt-BR", "en-BR"], "pt"), (["pt"], "pt"),
        (["en-GB"], "en-GB"), (["en-AU"], "en-GB"), (["en-IN"], "en-GB"), (["en-IE"], "en-GB"), (["en-NZ"], "en-GB"),
        (["en-US"], "en"), (["en"], "en"), (["en-CA"], "en"),
        (["fr-CA", "en-CA"], "fr-CA"), (["fr-FR"], "fr"), (["fr-BE"], "fr"), (["fr-CH"], "fr"),
        (["es-MX"], "es-419"), (["es-AR"], "es-419"), (["es-US"], "es-419"), (["es-ES"], "es"),
        (["it", "pt-PT"], "it"), (["pt-PT", "en"], "pt-PT"),
    ] as [([String], String)])
    func aRegionalInterfaceOpensInItsVariant(preferences: [String], expected: String) {
        #expect(Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: preferences).first == expected)
    }

    /// iOS doesn't look a string missing from a variant up in its base: it shows the English. So es-419, pt-PT and fr-CA have
    /// every string their base has; en-GB, whose base is the source language, has every one whose English isn't its key
    /// (plurals, keyed strings), the rest being the key. Each keeps the English's placeholders, has no dashes, and says some
    /// strings differently from its base.
    @Test(arguments: [
        ("es-419", "es", "Agregar"), ("pt-PT", "pt", "guião"), ("fr-CA", "fr", "courriel"), ("en-GB", "en", "colour"),
    ] as [(String, String, String)])
    func aRegionalVariantHasEveryString(variant: String, base: String, word: String) throws {
        let english = try #require(Self.strings("en"))
        let baseTable = try #require(Self.strings(base))
        let table = try #require(Self.strings(variant))
        let needed = base == "en" ? english.filter { $0.key != $0.value }.map(\.key) : Array(baseTable.keys)
        let missing = needed.filter { table[$0] == nil }
        #expect(missing.isEmpty, "\(variant) is missing \(missing.count): \(missing.prefix(5))")
        let mismatched = table.filter { key, text in english[key].map { Self.specifiers(in: text) != Self.specifiers(in: $0) } ?? false }
        #expect(mismatched.isEmpty, "\(variant): placeholders differ in \(mismatched.keys.prefix(5))")
        let dashes = CharacterSet(charactersIn: "\u{2012}\u{2013}\u{2014}\u{2015}\u{2E3A}\u{2E3B}\u{FE58}\u{FE63}\u{FF0D}")
        #expect(!table.values.contains { $0.rangeOfCharacter(from: dashes) != nil }, "\(variant) has a dash")
        #expect(table.contains { (baseTable[$0.key] ?? $0.key) != $0.value }, "\(variant) says nothing differently from \(base)")
        #expect(table.values.contains { $0.localizedCaseInsensitiveContains(word) }, "\(variant) never says « \(word) »")
    }

    @Test(arguments: CueLanguage.allCases)
    func theLanguageIsInTheApp(language: CueLanguage) throws {
        #expect(Bundle.main.localizations.contains { $0.caseInsensitiveCompare(language.interfaceLocalization) == .orderedSame })
        _ = try #require(Self.strings(language.interfaceLocalization), "\(language.interfaceLocalization) has no Localizable.strings")
    }

    @Test(arguments: CueLanguage.allCases.filter { $0.base != .english })
    func everyStringIsTranslatedAndKeepsItsPlaceholders(language: CueLanguage) throws {
        let english = try #require(Self.strings("en"))
        let table = try #require(Self.strings(language.interfaceLocalization))
        let missing = english.keys.filter { table[$0] == nil }
        // A key the language leaves out falls back to English: it is only allowed for text that is the same everywhere.
        let leftInEnglish = missing.filter { key in key.contains { $0.isLetter } && key.split(separator: " ").count >= 3 }
        #expect(leftInEnglish.isEmpty, "\(language.interfaceLocalization) is missing \(leftInEnglish.count): \(leftInEnglish.prefix(5))")
        var mismatched: [String] = []
        var reordered: [String] = []
        for (key, text) in table {
            guard let source = english[key] else { continue }
            if Self.specifiers(in: text) != Self.specifiers(in: source) { mismatched.append(key) }
            // Unnumbered specifiers fill in order: a translation that moves "%@" before "%lld" without numbering them
            // hands the number to the text one (a crash or garbage). Reordering needs %1$lld / %2$@.
            if !text.contains("$"), Self.specifiers(in: text, sorted: false) != Self.specifiers(in: source, sorted: false) {
                reordered.append(key)
            }
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !source.isEmpty { mismatched.append(key) }
        }
        #expect(mismatched.isEmpty, "\(language.interfaceLocalization): placeholders differ in \(mismatched.prefix(5))")
        #expect(reordered.isEmpty, "\(language.interfaceLocalization): placeholders moved without numbers in \(reordered.prefix(5))")
    }

    /// No dashes in any language (the owner's rule, LOCALIZATION.md §2.1): em and en dashes, the horizontal bar and their
    /// small and fullwidth forms. Hyphens inside words, the minus sign and Japanese ー are other characters and stay.
    @Test(arguments: CueLanguage.allCases)
    func noStringHasADash(language: CueLanguage) throws {
        let dashes = CharacterSet(charactersIn: "\u{2012}\u{2013}\u{2014}\u{2015}\u{2E3A}\u{2E3B}\u{FE58}\u{FE63}\u{FF0D}")
        for table in ["Localizable", "InfoPlist", "AppShortcuts"] {
            guard let path = Bundle.main.path(forResource: table, ofType: "strings", inDirectory: nil, forLocalization: language.interfaceLocalization),
                  let strings = NSDictionary(contentsOfFile: path) as? [String: String] else { continue }
            let dashed = strings.filter { $0.value.rangeOfCharacter(from: dashes) != nil }.map(\.key).sorted()
            #expect(dashed.isEmpty, "\(language.interfaceLocalization) \(table) has dashes in \(dashed.prefix(5))")
        }
    }

    @Test func theStringsThisWorkAddedAreInEveryLanguage() throws {
        let keys = [
            // The key the code looks up (`ScriptAIError`): two interpolations make two %@; translations may number them.
            "Apple Intelligence can’t translate between %@ and %@ yet.",
            "The result wasn’t in the right language, so your script is unchanged. Try again.",
            "Captions couldn’t listen for %@ in this take, so those parts may be missing. Check the lines or write them yourself.",
            "Apple Intelligence needs a short break. Try again in a few minutes.",
        ]
        for language in CueLanguage.allCases where language.base != .english {
            let table = try #require(Self.strings(language.interfaceLocalization))
            for key in keys {
                let text = try #require(table[key], "\(language.interfaceLocalization) lacks “\(key.prefix(40))…”")
                #expect(text != key, "\(language.interfaceLocalization) left “\(key.prefix(40))…” in English")
            }
        }
    }

    @Test func theSharingMessagesAreInEveryLanguage() throws {
        let keys = [
            "Shared with %@",
            "Sharing cancelled",
            "Couldn’t share · Try again",
            "%@ isn’t on this iPhone · Pick another app",
            "Opened %@ with your video · Cue can’t see if you post it",
            "%@ didn’t take the video",
            "Saved to Photos · Open %@ to post it",
        ]
        for language in CueLanguage.allCases where language.base != .english {
            let table = try #require(Self.strings(language.interfaceLocalization))
            for key in keys {
                let text = try #require(table[key], "\(language.interfaceLocalization) lacks “\(key.prefix(40))…”")
                #expect(text != key, "\(language.interfaceLocalization) left “\(key.prefix(40))…” in English")
                #expect(Self.specifiers(in: text) == Self.specifiers(in: key), "\(language.interfaceLocalization) changed the placeholders of “\(key.prefix(40))…”")
            }
        }
    }

    /// The My Cue Voice subtopic kept as "Football" (its saved id) reads as each country says the game: Soccer in US and Canadian
    /// English and Canadian French, Football in British English.
    @Test(arguments: [("en", "Soccer"), ("en-GB", "Football"), ("fr-CA", "Soccer"), ("fr", "Football"), ("pt", "Futebol")])
    func theFootballSubtopicReadsAsTheCountrySaysIt(localization: String, expected: String) {
        #expect(Self.strings(localization)?["Football"] == expected)
    }

    /// The cut-out creator VoiceOver names on the editor's preview (`PersonPlaceLayer`) has its own key, apart from the Edit Profile
    /// header "You": a language may word the two differently (pt-PT says «Sobre si» over the profile and «A sua figura» on the video).
    @Test func theCreatorsFigureIsNamedApartFromTheProfileHeader() throws {
        #expect(Self.strings("en")?["personPlace.you"] == "You")
        for localization in Bundle.main.localizations where localization != "Base" && !localization.hasPrefix("en") {
            let table = try #require(Self.strings(localization), "\(localization) has no Localizable.strings")
            let figure = try #require(table["personPlace.you"], "\(localization) lacks personPlace.you")
            #expect(!figure.isEmpty && figure != "You", "\(localization) left personPlace.you in English")
            #expect(table["You"] != nil, "\(localization) lacks the profile header")
        }
    }
}
