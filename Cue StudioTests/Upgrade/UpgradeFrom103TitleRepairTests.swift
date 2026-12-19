//
//  UpgradeFrom103TitleRepairTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The one time 1.0.4 rewrites what a creator saved (`ScriptTitle`, `AppServices.repairScriptTitles`): on a 1.0.3 library, the titles a
/// translation got with its language glued on ("Title (Portuguese (Brazil))", in the interface's language of the day) and a blank draft named
/// after a whole Find inspiration brief become one line; every other title, in every language, stays exactly as written, and nothing else of
/// a script or a take changes.
@MainActor
@Suite("Upgrade from 1.0.3: titles")
struct UpgradeFrom103TitleRepairTests {
    private typealias Fixture = Upgrade103Fixture

    /// The titles the repair changes in the fixture, by script.
    private let repaired: [Int: String] = [
        104: "Rotina da manhã",
        105: "Morning routine",
        106: "Viagem a Lisboa em 3 dias",
        // A creator's own "(English)" on an English script goes too: the rule can't tell it from a translation's name.
        107: "Intro",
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
        let expected: [Int: String] = [207: "Rotina da manhã", 208: "Morning routine"]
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

    @Test func itRunsOnce() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = repair(in: folder)
        let again = repair(in: folder)
        #expect(again.renamed == 0)
    }

    /// A translation 1.0.3 named in any of Cue's interface languages, into any of the script languages, loses the name; the same words in
    /// another language's script, or with another language's name, stay.
    @Test func everyInterfaceLanguagesTranslationNameGoes() {
        let localizations = Bundle.main.localizations.filter { $0 != "Base" }
        #expect(localizations.count >= 20)
        for localization in localizations {
            for language in CueLanguage.allCases {
                let name = language.name(in: Locale(identifier: localization))
                let script = TestData.script(title: "Minha rotina (\(name))", language: language)
                #expect(ScriptTitle.repaired(script)?.title == "Minha rotina", "\(localization) → \(language.rawValue)")
                let other = CueLanguage.allCases.first { $0 != language && $0.name(in: Locale(identifier: localization)) != name }
                if let other {
                    #expect(ScriptTitle.repaired(TestData.script(title: "Minha rotina (\(name))", language: other)) == nil, "\(localization)")
                }
            }
        }
    }
}
