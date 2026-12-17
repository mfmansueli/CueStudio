//
//  ScriptTitle.swift
//  Cue Studio
//

import Foundation

/// A script's title is one line of the creator's words, the one Scripts, Takes, the review, Ready to travel, post captions and notifications show.
/// Two ways put more in it until 17/12/2026, both seen on the owner's iPhone: a blank draft named after a Find inspiration brief took the whole
/// brief (its headline, "Angle: …" and "Open with: “…”") as its title, and a translation was named "Title (Portuguese (Brazil))", the source's
/// words with the language glued on. New scripts get one line (`draftParts(of:)`, the translation's own title); `repaired` cleans the ones saved
/// before, once (`version`, `DefaultsKey.scriptTitleRepair`). Pure.
nonisolated enum ScriptTitle {
    /// The version written once the saved titles were repaired; a later change of the rule asks for a new one.
    static let version = 1

    // MARK: - A blank draft from an idea

    /// A blank draft's title and page from an idea the creator writes by hand: a short idea of one line is the title alone; an idea of several
    /// lines (Find inspiration's brief) is named by its first line, the other lines on the page to write from; a long idea of one line is named
    /// by its first words (`IdeaPromptDraft.subject(of:)`) and kept whole on the page.
    static func draftParts(of idea: String) -> (title: String, page: String) {
        let text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if lines.count > 1 {
            return (IdeaPromptDraft.subject(of: lines[0]), lines.dropFirst().joined(separator: "\n"))
        }
        guard text.count > IdeaPromptDraft.subjectCharacters else { return (text, "") }
        return (IdeaPromptDraft.subject(of: text), text)
    }

    // MARK: - Titles saved before

    /// `script` with its title made one line again, or nil when it already is: the lines after the first go on an empty page (they were all there
    /// was of the idea) and are dropped from one with words; a translation's language name after the title goes (only the name of the
    /// script's own language, in a language Cue speaks: `names`).
    static func repaired(_ script: Script, names: (CueLanguage) -> [String] = languageNames) -> Script? {
        let title = script.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = draftParts(of: title)
        var fixed = script
        var newTitle = parts.title
        if title.contains(where: \.isNewline), !parts.page.isEmpty, script.isEmpty { fixed.text = parts.page }
        if !title.contains(where: \.isNewline) { newTitle = title }
        if let language = script.language { newTitle = withoutLanguageName(newTitle, names: names(language)) }
        guard newTitle != title || fixed.text != script.text else { return nil }
        fixed.title = newTitle
        return fixed
    }

    /// A take's copy of its script's title, one line again (`repaired(_:)`'s rule), or nil when it already is.
    static func repaired(takeTitle: String, language: CueLanguage?, names: (CueLanguage) -> [String] = languageNames) -> String? {
        let title = takeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        var newTitle = title.contains(where: \.isNewline) ? draftParts(of: title).title : title
        if let language { newTitle = withoutLanguageName(newTitle, names: names(language)) }
        return newTitle == title ? nil : newTitle
    }

    /// `title` without " (Portuguese (Brazil))" at its end, when what is in the brackets is one of `names` and something is left before it.
    static func withoutLanguageName(_ title: String, names: [String]) -> String {
        for name in names where !name.isEmpty {
            let suffix = " (\(name))"
            if title.hasSuffix(suffix), title.count > suffix.count {
                return String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return title
    }

    /// `language`'s name in every language Cue's interface speaks: a translation was named in the interface language of its day.
    static func languageNames(_ language: CueLanguage) -> [String] {
        let interfaces = Bundle.main.localizations.filter { $0 != "Base" } + ["en"]
        return Array(Set(interfaces.map { language.name(in: Locale(identifier: $0)) }))
    }
}
