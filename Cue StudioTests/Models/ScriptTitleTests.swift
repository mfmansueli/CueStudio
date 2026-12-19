//
//  ScriptTitleTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A script's title is one line: a brief never becomes a title, a translation's language name never sticks to one, and the titles saved that way
/// before 17/12/2026 are repaired once, only where Cue wrote them (a language's name with brackets of its own), never the creator's own label.
@Suite("ScriptTitle")
struct ScriptTitleTests {
    private static let brief = "Why saving feels harder than spending\nAngle: Explain one small habit.\nOpen with: “Saving isn't willpower.”"

    private static func names(_ language: CueLanguage) -> [String] {
        [language.name(in: Locale(identifier: "en")), language.name(in: Locale(identifier: "pt"))]
    }

    @Test func aShortIdeaIsTheTitleAlone() {
        let parts = ScriptTitle.draftParts(of: "  Three ways to focus \n")
        #expect(parts.title == "Three ways to focus" && parts.page.isEmpty)
    }

    @Test func aBriefIsNamedByItsFirstLineAndTheRestGoesOnThePage() {
        let parts = ScriptTitle.draftParts(of: Self.brief)
        #expect(parts.title == "Why saving feels harder than spending")
        #expect(parts.page == "Angle: Explain one small habit.\nOpen with: “Saving isn't willpower.”")
    }

    @Test func aLongIdeaOfOneLineIsKeptWholeOnThePage() {
        let idea = "A video about leaving my job to open a bakery." + String(repeating: " The first oven broke in the first week.", count: 12)
        let parts = ScriptTitle.draftParts(of: idea)
        #expect(parts.page == idea && parts.title.count <= IdeaPromptDraft.subjectCharacters)
    }

    /// The owner's Takes: "Transforming downtime into growth time (Portuguese (Brazil))", a translation into pt-BR named by the English title.
    @Test func aTranslationsLanguageNameIsTakenOffItsTitle() throws {
        var script = TestData.script(title: "Transforming downtime into growth time (Portuguese (Brazil))", text: "Olá.")
        script.language = .portugueseBrazil
        let fixed = try #require(ScriptTitle.repaired(script, names: Self.names))
        #expect(fixed.title == "Transforming downtime into growth time" && fixed.text == "Olá.")
        // Named in the interface language of its day.
        script.title = "Hábitos (Português (Brasil))"
        #expect(ScriptTitle.repaired(script, names: Self.names)?.title == "Hábitos")
    }

    /// Only the script's own language, at the very end, with something before it: everything else is the creator's.
    @Test func onlyThatExactPatternIsTouched() {
        var script = TestData.script(title: "Learning Spanish (Spanish)", text: "Hola.")
        script.language = .portugueseBrazil
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil, "another language's name stays")
        script.title = "(Portuguese (Brazil))"
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil, "nothing would be left")
        script.title = "Portuguese (Brazil) tips for beginners"
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil)
        script.language = nil
        script.title = "Habits (Portuguese (Brazil))"
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil, "no language: nothing to compare with")
        script.title = "Three ways to focus"
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil)
    }

    /// A plain language name is also how a creator labels a script ("Intro (English)" on an English one), and a script keeps no mark of being a
    /// translation: the title stays, even with the name among the ones looked for. Only a name with a region or a writing system in brackets of its
    /// own is Foundation's, the one Translate glued on.
    @Test func aPlainLanguageNameIsTheCreatorsAndStays() {
        var script = TestData.script(title: "Intro (English)", text: "Hello.")
        script.language = .english
        #expect(Self.names(.english).contains("English"))
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil, "the creator's own label")
        script.title = "Rotina da manhã (Inglês)"
        #expect(ScriptTitle.repaired(script, names: Self.names) == nil, "a translation named plainly can't be told from it: kept too")
        #expect(ScriptTitle.repaired(takeTitle: "Intro (English)", language: .english, names: Self.names) == nil)
        script.language = .englishUK
        script.title = "Intro (English (United Kingdom))"
        #expect(ScriptTitle.repaired(script, names: Self.names)?.title == "Intro")
    }

    @Test func onlyNamesWithBracketsOfTheirOwnAreCuesToTakeOff() {
        #expect(ScriptTitle.hasOwnBrackets("Portuguese (Brazil)"))
        #expect(ScriptTitle.hasOwnBrackets("葡萄牙语（巴西）"))
        #expect(!ScriptTitle.hasOwnBrackets("English"))
        #expect(!ScriptTitle.hasOwnBrackets("Chinese, Traditional"))
        #expect(ScriptTitle.withoutLanguageName("Intro (English)", names: ["English"]) == "Intro (English)")
        #expect(ScriptTitle.withoutLanguageName("Receita (Portuguese (Portugal))", names: ["Portuguese (Portugal)"]) == "Receita")
    }

    @Test func aBriefSavedAsATitleIsRepairedAndAnEmptyPageGetsTheRest() throws {
        let blank = TestData.script(title: Self.brief, text: "")
        let fixed = try #require(ScriptTitle.repaired(blank, names: Self.names))
        #expect(fixed.title == "Why saving feels harder than spending")
        #expect(fixed.text.hasPrefix("Angle: Explain one small habit."))
        // A page with words keeps them as they are.
        let written = TestData.script(title: Self.brief, text: "My own words.")
        let kept = try #require(ScriptTitle.repaired(written, names: Self.names))
        #expect(kept.title == "Why saving feels harder than spending" && kept.text == "My own words.")
    }

    @Test func aTakesTitleIsRepairedByTheSameRule() {
        #expect(ScriptTitle.repaired(takeTitle: Self.brief, language: nil, names: Self.names) == "Why saving feels harder than spending")
        #expect(ScriptTitle.repaired(takeTitle: "Habits (Portuguese (Brazil))", language: .portugueseBrazil, names: Self.names) == "Habits")
        #expect(ScriptTitle.repaired(takeTitle: "Habits", language: .portugueseBrazil, names: Self.names) == nil)
    }

    /// The names Cue looks for are the language's in every language its interface speaks, English included.
    @Test func theLanguageNamesIncludeEnglishAndTheInterfaces() {
        let names = ScriptTitle.languageNames(.portugueseBrazil)
        #expect(names.contains("Portuguese (Brazil)"))
    }
}
