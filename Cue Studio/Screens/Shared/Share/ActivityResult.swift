//
//  ActivityResult.swift
//  Cue Studio
//

import Foundation

/// How the system share sheet ended. Only `completed` means an activity took the item; even then it says nothing about
/// whether anything was published.
nonisolated enum ActivityResult: Equatable, Sendable {
    /// An activity accepted the items. `activityType` is its identifier (nil when the system doesn't give one).
    case completed(activityType: String?)
    /// The sheet was dismissed without an activity finishing.
    case cancelled
    /// No activity finished, but the creator went into another app from the sheet: an extension that opens its app (Instagram's Reel) never
    /// finishes, and stays open in Cue until it is closed. Nothing proves the video arrived; only the creator knows what happened there.
    /// `activityType`: the activity picked, when the sheet says (nil when Cue closed the sheet itself).
    case wentToAnotherApp(activityType: String?)
    case failed

    /// `completionWithItemsHandler`'s three arguments, told apart: an error is a failure even if the flag is set. `leftCue`: Cue went to the
    /// background while the sheet was up.
    init(activityType: String?, completed: Bool, error: Error?, leftCue: Bool = false) {
        if error != nil {
            self = .failed
        } else if completed {
            self = .completed(activityType: activityType)
        } else {
            self = leftCue ? .wentToAnotherApp(activityType: activityType) : .cancelled
        }
    }

    /// What the export ledger counts (`ExportLedgerService`): a finished activity; and for Instagram, whose extension never finishes, the creator
    /// going into Instagram from it, the same proof as Instagram's own hand-off (the app opened with the video). Nil when nothing surely left Cue.
    /// Instagram is known by the destination asked for, or, from the plain share sheet (no destination), by the activity the creator picked.
    func deliveryEvidence(to destination: ShareDestination?) -> DeliveryEvidence? {
        switch self {
        case .completed(let type): .activity(type: type)
        case .wentToAnotherApp where destination?.keepsItsExtensionOpen == true: .activity(type: nil)
        case .wentToAnotherApp(let type) where ShareDestination.reels.matches(activityType: type): .activity(type: type)
        case .wentToAnotherApp, .cancelled, .failed: nil
        }
    }
}
