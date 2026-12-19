//
//  TakesLanding.swift
//  Cue Studio
//

import Foundation

/// Takes opened on one video (a reminder set from Takes): the half that holds it, the video brought into view and lit for a moment
/// (`TakesViewModel.land`). A take that is gone opens To finish, nothing lit.
nonisolated struct TakesLanding: Equatable, Sendable {
    /// The take whose video is lit; nil when it is no longer in Cue.
    var takeID: UUID?
}
