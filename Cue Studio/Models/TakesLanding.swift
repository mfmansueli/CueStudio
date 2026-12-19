//
//  TakesLanding.swift
//  Cue Studio
//

import Foundation

/// Takes opened on one video (a reminder set from Takes, or the star just given): the half that holds it, the video brought into view and lit
/// for a moment (`TakesViewModel.land`). A reminder's take that is gone opens To finish, nothing lit.
nonisolated struct TakesLanding: Equatable, Sendable {
    /// The take whose video is lit; nil when it is no longer in Cue.
    var takeID: UUID?
    /// The creator just starred it (or took its star off) in its review: Takes waits until it is the screen in front, and keeps the search,
    /// the chips and the moment's screen it was left on.
    var isAfterStar = false
}
