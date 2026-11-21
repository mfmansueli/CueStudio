//
//  ShareHandoffResult.swift
//  Cue Studio
//

import Foundation

/// How a queue network's hand-off ended, as the queue hears it (8.1). Every route ends in one of these: the system share sheet, Instagram's composer,
/// TikTok's Share Kit, or an app opened. The queue asks "Posted on {network}?" after one that left Cue.
nonisolated enum ShareHandoffResult: Equatable, Sendable {
    /// The video went to the network's app, or may have: only the creator knows whether it went live.
    case handedOff
    /// It went to something that isn't a network (AirDrop, Messages, Save to Files…): the network still waits.
    case elsewhere
    case cancelled
    case failed

    /// The share sheet's word for it. Apple's own activities (AirDrop, Messages, Mail, Save to Files, Notes, Save Video…) are never a
    /// network. Any other app may be (TikTok's extension, Instagram's), so Cue asks; and so it does when the creator went into an app from the
    /// sheet (Instagram's extension opens Instagram and never finishes).
    init(_ result: ActivityResult) {
        switch result {
        case .completed(let type): self = Self.isApple(type) ? .elsewhere : .handedOff
        case .wentToAnotherApp: self = .handedOff
        case .cancelled: self = .cancelled
        case .failed: self = .failed
        }
    }

    /// An activity of iOS itself, by its identifier (`com.apple.UIKit.activity.AirDrop`, `com.apple.DocumentManagerUICore.SaveToFiles`…).
    static func isApple(_ activityType: String?) -> Bool { activityType?.hasPrefix("com.apple.") ?? false }
}
