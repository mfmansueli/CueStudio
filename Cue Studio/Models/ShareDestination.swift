//
//  ShareDestination.swift
//  Cue Studio
//

import Foundation

/// Where "Share to" sends a take. How the video gets there is `ShareRoute`: TikTok's Share Kit, Instagram's documented
/// hand-off, the system share sheet, or (where a platform takes nothing directly) saving to Photos and opening the app.
nonisolated enum ShareDestination: String, Codable, CaseIterable, Identifiable, Sendable {
    case tiktok, reels, shorts, youtube, linkedin, stories

    var id: String { rawValue }

    init(_ platform: Platform) {
        switch platform {
        case .tiktok: self = .tiktok
        case .reels: self = .reels
        case .shorts: self = .shorts
        case .youtube: self = .youtube
        case .linkedin: self = .linkedin
        case .stories: self = .stories
        }
    }

    var platform: Platform {
        switch self {
        case .tiktok: .tiktok
        case .reels: .reels
        case .shorts: .shorts
        case .youtube: .youtube
        case .linkedin: .linkedin
        case .stories: .stories
        }
    }

    /// Letters on the tile, as in the design.
    var glyph: String {
        switch self {
        case .tiktok: "T"
        case .reels: "R"
        case .shorts: "S"
        case .youtube: "Y"
        case .linkedin: "in"
        case .stories: "St"
        }
    }

    /// The app's name as the share sheet and the Home Screen show it (a brand, never translated): Reels and Stories are posted from Instagram,
    /// Shorts from YouTube.
    var appName: String {
        switch self {
        case .tiktok: "TikTok"
        case .reels, .stories: "Instagram"
        case .shorts, .youtube: "YouTube"
        case .linkedin: "LinkedIn"
        }
    }

    /// The app's own URL scheme; it opens where the creator picks the video.
    var appURL: URL? {
        switch self {
        case .tiktok: URL(string: "tiktok://")
        case .reels, .stories: URL(string: "instagram://")
        case .shorts, .youtube: URL(string: "youtube://")
        case .linkedin: URL(string: "linkedin://")
        }
    }

    /// The bundle-identifier prefix of the app's share-sheet activities, to tell whether the creator picked this app there.
    var activityTypePrefix: String {
        switch self {
        case .tiktok: "com.zhiliaoapp.musically"
        case .reels, .stories: "com.burbn.instagram"
        case .shorts, .youtube: "com.google.ios.youtube"
        case .linkedin: "com.linkedin"
        }
    }

    /// Its app's share extension opens the app and stays open in Cue until closed, never finishing (Instagram's Reel, Post and Story: an iPhone
    /// 15 Pro, 21/11/2026), so the share sheet closes itself when the creator comes back (`ActivityView.closesOnReturn`).
    var keepsItsExtensionOpen: Bool { appName == "Instagram" }

    /// True when the share-sheet activity that finished belongs to this destination's app.
    func matches(activityType: String?) -> Bool {
        guard let activityType else { return false }
        return activityType.hasPrefix(activityTypePrefix)
    }
}
