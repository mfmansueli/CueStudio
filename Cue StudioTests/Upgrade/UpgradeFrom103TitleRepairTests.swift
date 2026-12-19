//
//  UpgradeFrom103TitleRepairTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The one time 1.0.4 rewrites what a creator saved (`ScriptTitle`, `AppServices.repairScriptTitles`): on a 1.0.3 library, the titles a
/// translation got with its language glued on by a name only Foundation writes ("Title (Portuguese (Brazil))", in the interface's language of the
/// day) and a blank draft named after a whole Find inspiration brief become one line; every other title, in every language, stays exactly as
/// written (a creator's own "Intro (English)" too), and nothing else of a script or a take changes.
@MainActor
@Suite("Upgrade from 1.0.3: titles")
struct UpgradeFrom103TitleRepairTests {
    private typealias Fixture = Upgrade103Fixture

    /// The titles the repair changes in the fixture, by script. Not 107, the creator's own "Intro (English)" on an English script, nor 104, a
    /// translation 1.0.3 named "Rotina da manhã (Inglês)": a plain language name can't be told from the creator's label (a script keeps no mark of
    /// being a translation), so both stay as written.
    private let repaired: [Int: String] = [
        105: "Morning routine",
        106: "Viagem a Lisboa em 3 dias",
        112: "Receita",
        113: "Crêpes",
    ]

    /// Runs the repair as the launch does, on the fixture's files; the libraries as read again from disk.
    private func repair(in folder: URL) -> (scripts: [Script], takes: [Take], renamed: Int) {
        let library = ScriptLibraryService(repository: LocalScriptRepository(directory: folder.appending(path: "Library")))
        library.load()
        let takes = TakeLibraryService(repository: LocalTakeRepository(directory: folder.appending(path: "Takes")))
        takes.load()
        let renamed = library.repairTitles()
        let languages = Dictionary(library.scripts.map { ($0.id, $0.language) }, uniquingKeysWith: { first, _ in first })
        takes.repairTitles(renamed: renamed) { take in
            take.scriptID.flatMap { languages[$0] ?? nil } ?? take.scriptReference?.language
        }
        #expect(!library.saveFailed && !takes.saveFailed)
        let scripts = (try? LocalScriptRepository(directory: folder.appending(path: "Library")).load().scripts) ?? []
        let saved = (try? LocalTakeRepository(directory: folder.appending(path: "Takes")).loadTakes()) ?? []
        return (scripts, saved, renamed.count)
    }

    @Test func onlyGluedOnLanguagesAndBriefsChange() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let before = try JSONDecoder.library.decode(ScriptLibrarySnapshot.self, from: Fixture.data("scripts")).scripts
        let (after, _, renamed) = repair(in: folder)
        #expect(renamed == repaired.count)
        // The library's order is its own (newest first); what matters is that every script is there, once.
        #expect(Set(after.map(\.id)) == Set(before.map(\.id)) && after.count == before.count, "the same scripts")
        let saved = Dictionary(after.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for old in before {
            let number = Int(old.id.uuidString.suffix(3)) ?? 0
            let new = try #require(saved[old.id], "script \(number)")
            #expect(new.title == (repaired[number] ?? old.title), "script \(number): \(old.title) → \(new.title)")
            var same = new
            same.title = old.title
            same.text = old.text
            #expect(same == old, "script \(number): only the title (and an empty page) change")
        }
        // The brief's other lines go on the blank page they came from.
        let brief = try #require(after.first { $0.id == Fixture.id(106) })
        #expect(brief.text == "Angle: o que ninguém conta sobre Lisboa\nOpen with: “Eu errei tudo no primeiro dia.”")
    }

    @Test func takesFollowTheirScriptsTitle() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let before = try JSONDecoder.library.decode([Take].self, from: Fixture.data("takes"))
        let (_, after, _) = repair(in: folder)
        // 207 is 104's take: its script keeps its title, and so does it.
        let expected: [Int: String] = [208: "Morning routine"]
        #expect(Set(after.map(\.id)) == Set(before.map(\.id)) && after.count == before.count, "the same takes")
        let saved = Dictionary(after.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for old in before {
            let number = Int(old.id.uuidString.suffix(3)) ?? 0
            let new = try #require(saved[old.id], "take \(number)")
            #expect(new.scriptTitle == (expected[number] ?? old.scriptTitle), "take \(number)")
            var same = new
            same.scriptTitle = old.scriptTitle
            #expect(same == old, "take \(number): only the title changes")
        }
    }

    /// 105 is a translation as 1.0.3 named it (`ScriptDetailViewModel.translate`: "\(script.displayTitle) (\(language.localizedName))", the
    /// catalog's "%1$@ (%2$@)" in every language), into pt-BR with the interface in English: it gets its title back, and so does its take.
    @Test func aTranslationNamedWithARegionGetsItsTitleBack() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let before = try JSONDecoder.library.decode(ScriptLibrarySnapshot.self, from: Fixture.data("scripts")).scripts
        #expect(before.first { $0.id == Fixture.id(105) }?.title == "Morning routine (Portuguese (Brazil))", "the fixture as 1.0.3 wrote it")
        let (scripts, takes, _) = repair(in: folder)
        #expect(scripts.first { $0.id == Fixture.id(105) }?.title == "Morning routine")
        #expect(takes.first { $0.id == Fixture.id(208) }?.scriptTitle == "Morning routine")
    }

    /// 107 is the creator's own label of the language on an English script; 104 a translation 1.0.3 named in Portuguese ("Inglês"). Nothing 1.0.3
    /// kept tells the two apart, so a plain name is the creator's: both stay as written, and so does 104's take.
    @Test func aCreatorsOwnIntroEnglishStays() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (scripts, takes, _) = repair(in: folder)
        #expect(scripts.first { $0.id == Fixture.id(107) }?.title == "Intro (English)")
        #expect(scripts.first { $0.id == Fixture.id(104) }?.title == "Rotina da manhã (Inglês)")
        #expect(takes.first { $0.id == Fixture.id(207) }?.scriptTitle == "Rotina da manhã (Inglês)")
    }

    @Test func itRunsOnce() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = repair(in: folder)
        let again = repair(in: folder)
        #expect(again.renamed == 0)
    }

    /// A translation 1.0.3 named in any of Cue's interface languages loses the name when the name has brackets of its own (pt-BR and the regional
    /// variants in every language, Chinese and Norwegian in some); a plain name stays, and so does the same title on another language's script.
    @Test func onlyNamesWithBracketsOfTheirOwnGoInEveryInterfaceLanguage() {
        let localizations = Bundle.main.localizations.filter { $0 != "Base" }
        #expect(localizations.count >= 20)
        for localization in localizations {
            for language in [CueLanguage.portugueseBrazil, .portuguesePortugal, .englishUK, .spanishMexico, .frenchCanada] {
                #expect(ScriptTitle.hasOwnBrackets(language.name(in: Locale(identifier: localization))), "\(localization) → \(language.rawValue)")
            }
            for language in CueLanguage.allCases {
                let name = language.name(in: Locale(identifier: localization))
                let script = TestData.script(title: "Minha rotina (\(name))", language: language)
                let expected: String? = ScriptTitle.hasOwnBrackets(name) ? "Minha rotina" : nil
                #expect(ScriptTitle.repaired(script)?.title == expected, "\(localization) → \(language.rawValue): \(name)")
                let other = CueLanguage.allCases.first { $0 != language && $0.name(in: Locale(identifier: localization)) != name }
                if let other {
                    #expect(ScriptTitle.repaired(TestData.script(title: "Minha rotina (\(name))", language: other)) == nil, "\(localization)")
                }
            }
        }
    }
}
