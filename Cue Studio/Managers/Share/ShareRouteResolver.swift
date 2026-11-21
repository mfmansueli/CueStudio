//
//  ShareRouteResolver.swift
//  Cue Studio
//

import Foundation

/// Which route a destination takes, from what is true right now. Pure, so every combination is tested.
///
/// - With the general integration switch off, validated Reels can be enabled independently; other destinations use the system share sheet.
/// - TikTok: Share Kit, when the client key and redirect URI are set and the video fits (3 s to 10 min); else save and open.
/// - Reels and Stories: Instagram's hand-off, when the Meta app ID is set and the video fits that surface; else save and open. Instagram empties
///   the pasteboard as it reads the video, so the post text the creator was told is copied would be gone at Paste, and Cue, in the background by
///   the time Instagram has asked "Allow Paste", can't write it back (an iPhone 15 Pro, 21/11/2026): with post text to paste, the video goes
///   through the system share sheet instead (Instagram › Reel), where the copied text stays and Paste works.
/// - YouTube and Shorts: the system share sheet (YouTube's share extension, when the installed version has one).
/// - LinkedIn: LinkedIn documents no way to take a video from another app, so the video is saved to Photos and Cue recommends
///   posting it from the app.
/// - Whether the app is installed is not asked (iOS 27 deprecates `canOpenURL`): the route is tried, and an app that doesn't open sends
///   the video to the system share sheet (`ShareOutcome.unavailable`).
nonisolated enum ShareRouteResolver {
    /// TikTok Share Kit: "total video duration should be longer than 3 seconds" and up to 10 minutes.
    static let tikTokDurationRange: ClosedRange<TimeInterval> = 3...600

    static func route(
        for destination: ShareDestination, configuration: ShareIntegrationConfiguration, duration: TimeInterval, hasPostText: Bool = false
    ) -> ShareRoute {
        let route = integrationRoute(for: destination, configuration: configuration, duration: duration)
        if case .instagramHandoff = route, hasPostText { return .activitySheet }
        return route
    }

    private static func integrationRoute(
        for destination: ShareDestination, configuration: ShareIntegrationConfiguration, duration: TimeInterval
    ) -> ShareRoute {
        // Reels is validated independently; every other destination stays on the system sheet until its own test.
        if !configuration.integrationsEnabled {
            guard destination == .reels, configuration.instagramReelsEnabled, configuration.isInstagramConfigured,
                  InstagramSurface.reels.accepts(duration: duration) else { return .activitySheet }
            return .instagramHandoff(.reels)
        }
        if configuration.instagramOnly, destination != .reels, destination != .stories { return .activitySheet }
        if configuration.tikTokOnly, destination != .tiktok {
            guard destination == .reels, configuration.instagramReelsEnabled, configuration.isInstagramConfigured,
                  InstagramSurface.reels.accepts(duration: duration) else { return .activitySheet }
            return .instagramHandoff(.reels)
        }
        switch destination {
        case .tiktok:
            return configuration.isTikTokConfigured && tikTokDurationRange.contains(duration) ? .shareKit : .saveAndOpen
        case .reels:
            return configuration.isInstagramConfigured && InstagramSurface.reels.accepts(duration: duration)
                ? .instagramHandoff(.reels) : .saveAndOpen
        case .stories:
            return configuration.isInstagramConfigured && InstagramSurface.stories.accepts(duration: duration)
                ? .instagramHandoff(.stories) : .saveAndOpen
        case .shorts, .youtube:
            return .activitySheet
        case .linkedin:
            return .saveOnly
        }
    }
}
