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
    /// How long each of `parts` plays: its take's length, or its share of it for a take in pieces (a drag forward skipped a stretch).
    var partSeconds: [TimeInterval] = []
    /// Stretches of the script no take says yet, in a video in parts.
    var partsToRecord = 0
    /// The strip under a video in parts, in the script's order: each part and each stretch still to record (`Segment.isMissing`).
    var segments: [Segment] = []
    /// One part so far, words still to record (`TakeParts.lonePart`): shown as a video in parts, never Ready to post.
    var isLonePart = false
    /// Apart, and an edit left open on one of its takes (a Quick edit draft) already has every part playing in it (`TakeStage.holds`): the
    /// creator saw them together in the editor and left before Done. Takes reads it as any open edit ("Edit", under Editing); Save and Share
    /// still wait for Done (`isApart`).
    var draftHoldsParts = false
    /// How a finished video went out (shared or only saved, where, when); nil for one still to finish, or when nothing says.
    var finish: TakeFinish?

    /// One piece of the strip under a video in parts, as long as it plays.
    struct Segment: Hashable, Sendable {
        let seconds: TimeInterval
        let isMissing: Bool
    }

    var id: String { takes.first?.videoKey.id ?? "" }

    var isInParts: Bool { parts.count > 1 || isLonePart }

    /// In parts, and no edit puts them together yet: "Edit video" makes them one.
    var isApart: Bool { isInParts && holder == nil }

    /// Apart, and no draft has them together either: the card's step is "Put together", under Put together.
    var waitsToBePutTogether: Bool { isApart && !draftHoldsParts }

    /// In parts, the take whose edit holds them together (`TakeStage.holder`).
    var holder: Take? { isInParts ? TakeStage.holder(of: takes, playing: parts.map(\.id)) : nil }

    /// The take the video is shown and opened through: in parts, the one whose edit holds them, else the first part; otherwise the take
    /// marked best, or the newest, and a take recorded after the starred one first (the video was filmed again).
    var best: Take? {
        if isInParts { return holder ?? parts.first }
        return TakeStage.takeAfterStar(in: takes) ?? starred ?? takes.first
    }

    /// How long it plays: its edit's, or all its parts one after the other until they are put together.
    var duration: TimeInterval? {
        if isApart { return (partSeconds.isEmpty ? parts.map(\.duration) : partSeconds).reduce(0, +) }
        return best?.duration
    }

    /// Finished, and only saved: what is left is to post it, so its tag is a step ("SAVED ›" opens Share).
    var isOnlySaved: Bool { stage == .shared && finish?.kind == .saved }

    /// The tag leads to a step; a shared video's says it is done.
    var hasStep: Bool { stage != .shared || isOnlySaved }

    /// The networks a shared video was confirmed on.
    private var networks: [Platform] { stage == .shared ? finish?.networks ?? [] : [] }

    /// What VoiceOver says of its stage: parts no edit or draft has together "Put together" (never "In edit"), a finished video "Saved" or
    /// "Shared with TikTok and Shorts", else the stage's sentence.
    var stageSentence: String {
        if waitsToBePutTogether { return String(localized: "Put together") }
        if isOnlySaved { return TakeFinish.savedLabel }
        guard !networks.isEmpty else { return stage.sentence }
        let names = networks.map(\.label).formatted(.list(type: .and).locale(.interface))
        return String(localized: "Shared with \(names)")
    }

    /// What the tag may say in a row of the list, the fullest first, for the row to pick the one that fits: "Shared · TikTok · Reels · +1",
    /// "Shared · TikTok · +2", "Shared". One for any other video, the poster's.
    var rowTagLabels: [String] {
        guard !networks.isEmpty else { return [nextStep] }
        let shown = stride(from: min(networks.count, Self.networksOnTag), through: 1, by: -1).map { count in
            let rest = networks.count - count
            let more = rest > 0 ? ["+" + rest.formatted(.number.locale(.interface))] : []
            return BidiText.list([nextStep] + networks.prefix(count).map(\.label) + more)
        }
        return shown + [nextStep]
    }

    private static let networksOnTag = 2

    /// The day Takes files a finished video under: when it last went out; when nothing says, its newest recording.
    var filedAt: Date? {
        (stage == .shared ? finish?.date : nil) ?? latest?.recordedAt
    }

    /// A video in parts has no best take of its own (each part has its take): no "Mark as best" in its menu, and no star on its list row.
    var offersBest: Bool { !isInParts }

    /// "Record what's left" in its menu, put together or not, while words of its script are still to record.
    var offersRecordWhatsLeft: Bool { isInParts && partsToRecord > 0 }

    /// The take marked best, if any.
    var starred: Take? { takes.first(where: \.isBest) }

    /// The most recent recording.
    var latest: Take? { takes.max { $0.recordedAt < $1.recordedAt } }

    /// When the video was last worked on: a take recorded, its star given or taken off, an edit kept with Done (`Take.workedOnAt`), or an
    /// edit left open saved (`draftSavedAt`, by take). The one rule of To finish's order and of what waits over a month (`TakeShelves`), so
    /// what the creator just touched is at the top of its section.
    func lastActivity(draftSavedAt: (UUID) -> Date? = { _ in nil }) -> Date? {
        takes.flatMap { [$0.recordedAt, $0.bestMarkedAt, $0.workedOnAt, draftSavedAt($0.id)] }.compactMap { $0 }.max()
    }

    /// The take whose review a tap opens: in parts, the one holding the edit, else the newest part (where the creator stopped); otherwise
    /// the best.
    var opening: Take? {
        isInParts ? holder ?? latest : best
    }

    var isEdited: Bool { takes.contains(where: \.isEdited) }

    /// The step the card's tag leads to, in the stage's words: "Pick a take", "Put together" (a video in parts no edit or draft has together
    /// yet), "Edit", "Post", "Saved" (opens Share: what is left is to post it); "Shared" leads nowhere (`hasStep`).
    var nextStep: String {
        switch stage {
        case .pick: String(localized: "Pick a take")
        case .edit where waitsToBePutTogether: String(localized: "Put together")
        case .edit: String(localized: "Edit")
        case .ready: String(localized: "Post")
        case .shared: isOnlySaved ? TakeFinish.savedLabel : String(localized: "Shared")
        }
    }

    /// The pieces of the strip: `parts` in order with each stretch still to record where it goes (`TakeParts.Missing.position`), as long as
    /// the parts are on average.
    static func segments(of parts: [Take], missingAt positions: [Int]) -> [Segment] {
        segments(seconds: parts.map(\.duration), missingAt: positions)
    }

    /// The strip from how long each part plays.
    static func segments(seconds: [TimeInterval], missingAt positions: [Int]) -> [Segment] {
        let average = seconds.isEmpty ? 1 : seconds.reduce(0, +) / Double(seconds.count)
        var segments: [Segment] = []
        for index in 0...seconds.count {
            segments += positions.filter { $0 == index }.map { _ in Segment(seconds: average, isMissing: true) }
            if index < seconds.count { segments.append(Segment(seconds: seconds[index], isMissing: false)) }
        }
        return segments
    }

    /// What the card says it holds, never both words: "3 parts · 1 to record" (or "· 1:20" once nothing is left) for a video in parts,
    /// "3 takes · 0:58" or "1 take · 0:48" for whole versions.
    var contentsLabel: String {
        if let parts = partsLabel { return parts }
        return duration.map { holdsLabel + " · " + DurationText.clock($0) } ?? holdsLabel
    }

    /// What it holds without the length, for a row whose thumbnail already says it: "3 parts · 1 to record", "3 takes", "1 take".
    var holdsLabel: String {
        if let parts = partsLabel { return parts }
        return takes.count == 1 ? String(localized: "1 take") : String(localized: "\(takes.count) takes")
    }

    /// "Dec 17": the day of its newest recording; of a finished video, the day it went out (`filedAt`), the one its section goes by.
    var dateLabel: String {
        filedAt.map { TakeDateLabel.short($0) } ?? ""
    }

    private var partsLabel: String? {
        guard isInParts else { return nil }
        let rest = partsToRecord > 0 ? String(localized: "\(partsToRecord) to record") : DurationText.clock(duration ?? 0)
        return String(localized: "\(parts.count) parts") + " · " + rest
    }

    /// "3 takes · Best: Take 3"; in parts, "3 parts · 1 to record" or "3 parts · 1:20".
    var takesLabel: String? {
        if let partsLabel { return partsLabel }
        guard takes.count > 1 else { return nil }
        let count = String(localized: "\(takes.count) takes")
        guard let starred else { return count }
        return count + " · " + String(localized: "Best: \(starred.label)")
    }
}
