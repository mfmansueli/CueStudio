//
//  TakeVideo.swift
//  Cue Studio
//

import Foundation

/// One row of the Takes library: the takes of one script recorded for one network (`TakeVideoKey`; a freestyle recording stands alone),
/// shown through its best take, at the stage its takes put it in. A script recorded for two networks is two cards with the same title and
/// their own "● NETWORK · 1:02" footers.
nonisolated struct TakeVideo: Hashable, Identifiable, Sendable {
    /// Newest number first.
    let takes: [Take]
    let title: String
    /// The network the takes were recorded for (never the script's current one, never where it was posted).
    let platform: Platform?
    /// Derived from the takes and the open edits (`TakeStage`), never set by hand.
    var stage: TakeStage = .ready
    /// Recorded in parts (`TakeParts`): one take for each part, in the script's order. Empty for any other video.
    var parts: [Take] = []
    /// Stretches of the script no take says yet, in a video in parts.
    var partsToRecord = 0

    var id: String { takes.first?.videoKey.id ?? "" }

    var isInParts: Bool { parts.count > 1 }

    /// In parts, and no edit puts them together yet: "Edit video" makes them one.
    var isApart: Bool { isInParts && !TakeStage.isPutTogether(takes) }

    /// The take the video is shown and opened through: in parts, the one whose edit holds them, else the first part; otherwise the take
    /// marked best, or the newest, and a take recorded after the starred one first (the video was filmed again).
    var best: Take? {
        if isInParts { return takes.first(where: \.isEdited) ?? parts.first }
        return TakeStage.takeAfterStar(in: takes) ?? starred ?? takes.first
    }

    /// How long it plays: its edit's, or all its parts one after the other until they are put together.
    var duration: TimeInterval? {
        if isApart { return parts.reduce(0) { $0 + $1.duration } }
        return best?.duration
    }

    /// The take marked best, if any.
    var starred: Take? { takes.first(where: \.isBest) }

    /// The most recent recording decides where the video sits (Today, Yesterday, This week, This month, a month).
    var latest: Take? { takes.max { $0.recordedAt < $1.recordedAt } }

    /// The take whose review a tap opens: in parts, the one holding the edit, else the newest part (where the creator stopped); otherwise
    /// the best.
    var opening: Take? {
        isInParts ? takes.first(where: \.isEdited) ?? latest : best
    }

    var isEdited: Bool { takes.contains(where: \.isEdited) }

    /// "3 takes · Best: Take 3"; in parts, "3 parts · 1:20 · 1 to record".
    var takesLabel: String? {
        if isInParts {
            var label = String(localized: "\(parts.count) parts") + " · " + DurationText.clock(duration ?? 0)
            if partsToRecord > 0 { label += " · " + String(localized: "\(partsToRecord) to record") }
            return label
        }
        guard takes.count > 1 else { return nil }
        let count = String(localized: "\(takes.count) takes")
        guard let starred else { return count }
        return count + " · " + String(localized: "Best: \(starred.label)")
    }
}
