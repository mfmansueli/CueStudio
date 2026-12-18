//
//  ThreePauses.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// An edit whose cuts are decided ahead of the export (`JoinChecks`, `MorphCutChoice`): three pauses of different lengths cut out.
enum ThreePauses {
    /// A 20 s take with three pauses cut out, heard 1 s, 2.5 s and 1.6 s long, in that order: its cuts are clips 1, 2 and 3.
    static func edit() -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        let pauses = [
            (heard: TimeSpan(start: 2, end: 3), removed: TimeSpan(start: 2.3, end: 2.7)),
            (heard: TimeSpan(start: 6, end: 8.5), removed: TimeSpan(start: 6.5, end: 8)),
            (heard: TimeSpan(start: 12, end: 13.6), removed: TimeSpan(start: 12.4, end: 13.2)),
        ]
        var suggestions: [CleanUpSuggestion] = []
        for pause in pauses {
            var suggestion = CleanUpSuggestion(kind: .pause, span: pause.removed, confidence: 0.95, status: .removed)
            _ = edit.timeline.remove([suggestion])
            suggestion.span = pause.heard
            suggestion.removedSpan = pause.removed
            suggestions.append(suggestion)
        }
        edit.suggestions = suggestions
        return edit
    }
}
