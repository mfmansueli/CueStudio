//
//  ScriptTitleRepairTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The one-time repair of the titles saved before 17/12/2026 (`ScriptTitle`), in the libraries: the scripts keep their date and place, and their
/// takes follow them.
@MainActor
@Suite("Script title repair")
struct ScriptTitleRepairTests {
    @Test func scriptsAndTheirTakesGetOneLineAndKeepTheirDate() throws {
        let briefTitle = "Why saving feels harder\nAngle: One habit.\nOpen with: “Saving isn't willpower.”"
        let brief = TestData.script(title: briefTitle, text: "")
        var translated = TestData.script(title: "Transforming downtime into growth time (Portuguese (Brazil))", text: "Olá.")
        translated.language = .portugueseBrazil
        let plain = TestData.script(title: "Three habits", text: "Words.")
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [brief, translated, plain]))
        library.load()
        let dates = Dictionary(uniqueKeysWithValues: library.scripts.map { ($0.id, $0.updatedAt) })
        let renamed = library.repairTitles()
        #expect(renamed.count == 2)
        #expect(library.script(id: brief.id)?.title == "Why saving feels harder")
        #expect(library.script(id: brief.id)?.text.hasPrefix("Angle: One habit.") == true)
        #expect(library.script(id: translated.id)?.title == "Transforming downtime into growth time")
        #expect(library.script(id: plain.id)?.title == "Three habits")
        #expect(library.scripts.allSatisfy { dates[$0.id] == $0.updatedAt }, "a repair is not an edit")

        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [
            TestData.take(scriptID: brief.id, title: briefTitle),
            TestData.take(scriptID: translated.id, title: translated.title),
            TestData.take(scriptID: plain.id, title: "Three habits"),
        ]))
        takes.load()
        let languages = [translated.id: CueLanguage.portugueseBrazil]
        #expect(takes.repairTitles(renamed: renamed) { $0.scriptID.flatMap { languages[$0] } } == 2)
        #expect(Set(takes.takes.map(\.scriptTitle)) == ["Why saving feels harder", "Transforming downtime into growth time", "Three habits"])
        // Run again: nothing left to repair.
        #expect(library.repairTitles().isEmpty)
    }
}
