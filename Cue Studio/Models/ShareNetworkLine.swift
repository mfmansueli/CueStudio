//
//  ShareNetworkLine.swift
//  Cue Studio
//

import Foundation

/// The mono line under a network in "Share to universe" (8.1): what the video does there. "9:16 · 0:52 · TARGET LENGTH" when it is inside the network's ideal
/// range, how far off when it is not, "PAST THE 3:00 MAXIMUM" past the longest video the network takes as this post, and for YouTube a
/// vertical video of up to three minutes "POSTS AS A SHORT".
nonisolated enum ShareNetworkLine {
    /// YouTube posts a vertical video of up to three minutes as a Short.
    static let shortsLimit: TimeInterval = 180

    static func text(
        for network: ShareDestination, aspect: String, isVertical: Bool, seconds: TimeInterval, ideal: ClosedRange<TimeInterval>,
        maximum: TimeInterval? = nil
    ) -> String {
        if network == .youtube, isVertical, seconds <= shortsLimit { return String(localized: "\(aspect) · POSTS AS A SHORT") }
        let clock = DurationText.clock(seconds)
        if let maximum, seconds > maximum {
            return String(localized: "\(aspect) · \(clock) · PAST THE \(DurationText.clock(maximum)) MAXIMUM")
        }
        switch LengthFit(seconds: seconds, ideal: ideal).verdict {
        case .fits: return String(localized: "\(aspect) · \(clock) · TARGET LENGTH")
        case .under(let gap): return String(localized: "\(aspect) · \(clock) · \(DurationText.remaining(gap).uppercased()) UNDER")
        case .over(let gap): return String(localized: "\(aspect) · \(clock) · \(DurationText.remaining(gap).uppercased()) OVER")
        }
    }

    /// The networks the picker lists: the five that people post to.
    static var networks: [ShareDestination] { networks(onMac: ProcessInfo.processInfo.isiOSAppOnMac) }

    /// On a Mac, where Cue runs as an iPad app, the three it can reach: TikTok and Instagram have no app for a Mac (their App Store
    /// pages list none; Cue's hand-off to either never opens there, 23/11/2026).
    static func networks(onMac: Bool) -> [ShareDestination] {
        let all: [ShareDestination] = [.tiktok, .reels, .shorts, .youtube, .linkedin]
        return onMac ? all.filter { $0 != .tiktok && $0 != .reels } : all
    }
}
