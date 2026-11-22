//
//  IdeaLibraryTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The idea library the app holds (`IdeaLibrary`, `IdeaLibraryPack`): a pack for each of Cue's 20 languages, about thirty to forty whole briefs a
/// first-flight topic in the pack's own language, read as starters.
@Suite("IdeaLibrary")
struct IdeaLibraryTests {
    /// The String Catalog's languages.
    static let localizations = [
        "en", "ar", "da", "de", "es", "fr", "hi", "id", "it", "ja", "ko", "nb", "nl", "pt", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant",
    ]

    @Test func theWriterAsksForEveryThemeOnce() {
        let asked = IdeaLibraryDeviceTests.pairs.flatMap(\.self)
        #expect(asked.count == Set(asked).count)
        #expect(Set(asked) == Set(Niche.offered))
    }

    /// The regional variants with a pack of their own, and the language each pack says it is in (its base).
    static let variants: [(String, String)] = [("es-419", "es"), ("pt-PT", "pt"), ("en-GB", "en"), ("fr-CA", "fr")]
    /// Each pack the app holds, with the language it says it is in.
    static let packs: [(String, String)] = localizations.map { ($0, $0) } + variants

    @Test(arguments: Self.packs)
    func everyLanguageHasAPackAboutEveryTopic(_ localization: String, language: String) throws {
        let pack = try #require(IdeaLibrary.load(localization), "No pack for \(localization)")
        #expect(pack.language == language)
        #expect(pack.version == IdeaLibraryPack.currentVersion)
        // Every theme the first flight offers (the 24 added on 03/11/2026 too).
        for niche in Niche.offered {
            let ideas = pack.ideas.filter { $0.topic == niche.rawValue }
            #expect(ideas.count >= 30, "\(localization) \(niche.rawValue): \(ideas.count)")
            #expect(Set(ideas.map(\.title)).count == ideas.count, "\(localization) \(niche.rawValue): a title twice")
            #expect(Set(ideas.map(\.angle)).count >= 12, "\(localization) \(niche.rawValue): few angles")
        }
        for idea in pack.ideas {
            #expect(IdeaAngle(rawValue: idea.angle) != nil && Niche(rawValue: idea.topic) != nil)
            #expect(!idea.title.isEmpty && !idea.pointOfView.isEmpty && !idea.openingLine.isEmpty)
        }
        // What the card and the field get: within the card's limit, like the model's ideas, and the field's 200.
        for idea in Niche.offered.flatMap({ IdeaLibrary.ideas(for: $0, in: pack) }) {
            let brief = try #require(idea.brief)
            #expect(brief.fitted(to: IdeaBriefReader.cardLimit) == brief, "\(localization): \(idea.title)")
            #expect(brief.composerText.count <= IdeaPromptDraft.maxCharacters, "\(localization): \(idea.title)")
            #expect(idea.title == brief.subject)
        }
    }

    /// Latin American Spanish (es-419) reads its own pack, in its own words, and Spain's Spanish (es) Spain's; so do European Portuguese,
    /// British English and Canadian French; another regional variant reads its language's pack (de-AT is German); a language Cue doesn't
    /// have reads none.
    @Test func aRegionalVariantReadsItsOwnPackOrItsLanguages() throws {
        let spain = try #require(IdeaLibrary.load("es"))
        let latinAmerica = try #require(IdeaLibrary.load("es-419"))
        #expect(latinAmerica.language == "es" && spain.language == "es")
        #expect(latinAmerica.ideas.count == spain.ideas.count)
        let words = { (pack: IdeaLibraryPack, pattern: String) in
            pack.ideas.filter { idea in
                [idea.title, idea.openingLine, idea.pointOfView].contains { $0.range(of: pattern, options: .regularExpression) != nil }
            }.count
        }
        #expect(words(spain, #"\b[Vv]ideos?\b"#) == 0, "Spain says « vídeo »")
        #expect(words(latinAmerica, #"\b[Vv]ídeos?\b|\bordenador|\bcoches?\b"#) == 0, "Latin America says « video », « computadora », « auto »")
        let pairs = [("pt-PT", "pt", #"\b[Vv]ocê\b"#), ("en-GB", "en", #"\b[Cc]olor\b|\b[Ff]avorite"#)]
        for (variant, base, baseWords) in pairs {
            let own = try #require(IdeaLibrary.load(variant))
            let language = try #require(IdeaLibrary.load(base))
            #expect(own.language == base && own.ideas.count == language.ideas.count, "\(variant)")
            #expect(own.ideas != language.ideas, "\(variant) reads its own pack")
            #expect(words(own, baseWords) == 0, "\(variant) says it its own way")
        }
        #expect(try #require(IdeaLibrary.load("fr-CA")).ideas != IdeaLibrary.load("fr")?.ideas)
        #expect(IdeaLibrary.load("de-AT")?.language == "de")
        #expect(IdeaLibrary.load("ru") == nil)
        #expect(IdeaLibrary.load("ru-RU") == nil)
    }

    /// A regional variant's own pack writes its briefs in that variant (es-419's for es-MX, the variant Cue offers for Latin America); another
    /// pack, or a variant read through its language's, in the pack's language.
    @Test func aVariantsOwnPackWritesItsBriefsInTheVariant() throws {
        let cases = [("es-419", "es-MX"), ("pt-PT", "pt-PT"), ("en-GB", "en-GB"), ("fr-CA", "fr-CA"), ("es", "es"), ("pt", "pt"), ("de-AT", "de")]
        for (localization, expected) in cases {
            let pack = try #require(IdeaLibrary.load(localization))
            let briefs = Niche.allCases.flatMap { IdeaLibrary.ideas(for: $0, in: pack) }.compactMap(\.brief?.language)
            #expect(!briefs.isEmpty && briefs.allSatisfy { $0 == expected }, "\(localization)")
        }
    }

    @Test func aPacksIdeasAreStartersWithWholeBriefs() throws {
        let pack = IdeaLibraryPack(language: "pt", ideas: [
            .init(topic: "beauty", angle: "myth", title: "Protetor com cor substitui a base?", pointOfView: "Compare cobertura e proteção.",
                  openingLine: "Muita gente troca a base pelo protetor com cor."),
            .init(topic: "food", angle: "list", title: "Três temperos para arroz", pointOfView: "Mostre cada um.", openingLine: "Arroz sem graça nunca mais."),
            .init(topic: "beauty", angle: "unknown", title: "Ignored", pointOfView: "x", openingLine: "y"),
        ])
        let ideas = IdeaLibrary.ideas(for: .beauty, in: pack)
        #expect(ideas.count == 1)
        let idea = try #require(ideas.first)
        #expect(idea.angle == nil, "a starter, shown once (not the model's)")
        #expect(idea.kind == IdeaAngle.myth.kind)
        #expect(idea.brief?.angle == "Compare cobertura e proteção.")
        #expect(idea.brief?.angleKind == "myth")
        #expect(idea.brief?.topicKey == "beauty")
        #expect(idea.brief?.language == "pt")
        #expect(IdeaLibrary.ideas(for: .beauty, in: nil).isEmpty)
    }
}
