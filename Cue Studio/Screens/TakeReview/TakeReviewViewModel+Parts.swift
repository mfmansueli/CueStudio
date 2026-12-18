//
//  TakeReviewViewModel+Parts.swift
//  Cue Studio
//

import Foundation

extension TakeReviewViewModel {
    /// Where Edit goes from `take` (`PartsEditEntry`).
    func editEntry(for take: Take) -> PartsEditEntry {
        let parts = takes.parts(of: take, script: library.script(id: take.scriptID))
        return PartsEditEntry.of(take, parts: parts, draftHoldsParts: { [drafts] in drafts.draft(for: $0)?.edit.partsSeen != nil })
    }

    /// Before you edit for `parts`: a take picked there becomes its part's star.
    func beforeYouEdit(_ parts: TakeParts, preferences: EditorPreferencesStoring = EditorPreferencesStore()) -> BeforeYouEditViewModel {
        let script = parts.parts.first.flatMap { library.script(id: $0.take.scriptID) }
        return BeforeYouEditViewModel(parts: parts, script: script, takes: takes, preferences: preferences)
    }
}
