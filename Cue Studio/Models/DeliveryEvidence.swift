//
//  DeliveryEvidence.swift
//  Cue Studio
//

import Foundation

/// Proof that a video left Cue. Only a case here can make an export count: opening another app is not one, and
/// neither is a file prepared inside Cue.
nonisolated enum DeliveryEvidence: Codable, Equatable, Hashable, Sendable {
    /// iOS accepted the video into the photo library. `assetID` is the new asset's local identifier.
    case photoLibrary(assetID: String?)
    /// A share-sheet activity finished with `completed == true`. `type` is its `UIActivity.ActivityType` raw value.
    case activity(type: String?)
    /// The video's data was put on the system pasteboard for Instagram's composer and Instagram opened (`InstagramShareManager`). It left
    /// Cue's hands; Instagram answers nothing, so whether it read the video, and whether it is posted, is unknown.
    case pasteboardHandoff
    /// TikTok's Share Kit called back with a success (or "saved as draft") state: TikTok has the video.
    case tikTokShareKit

    /// No platform reports the moment of publication, so no evidence ever proves it: the share sheet finishing says the
    /// file was accepted by an app, Share Kit says TikTok received it and the pasteboard hand-off says Instagram was opened with it,
    /// nothing more. Messages and celebrations must read "shared" or "delivered", never "posted".
    var confirmsPublication: Bool { false }

    /// The video stayed with the creator: in Photos, in Files, or sent by AirDrop (owner's rule, 19/12/2026). Anything else left their hands
    /// (a network, WhatsApp, Messages, Mail) or may have, and `TakeFinish` never calls it saved.
    var staysWithTheCreator: Bool {
        switch self {
        case .photoLibrary: true
        case .activity(let type): type.map(Self.keepingActivities.contains) ?? false
        case .pasteboardHandoff, .tikTokShareKit: false
        }
    }

    /// iOS's own activities that keep the video with the creator: Save Video, Save to Files (and its older name) and AirDrop.
    private static let keepingActivities: Set<String> = [
        "com.apple.UIKit.activity.SaveToCameraRoll", "com.apple.UIKit.activity.AirDrop", "com.apple.DocumentManagerUICore.SaveToFiles",
        "com.apple.CloudDocsUI.AddToiCloudDrive",
    ]
}
