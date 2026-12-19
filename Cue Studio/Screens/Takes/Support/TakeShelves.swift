//
//  TakeShelves.swift
//  Cue Studio
//

import Foundation

/// The two halves of Takes from the videos the filters leave (6.2). **To finish**, by moment in the order of the work (`TakeMoment`), each
/// with up to six videos, newest first, and the rest behind "Show all N ›"; a video no one touched for over a month leaves its moment for
/// **Waiting over a month**, last and closed, so what is moving stays on top. **Shared**, by date (`TakeDay`). And the search, over both.
/// Pure: the clock and the last touch come in.
nonisolated struct TakeShelves: Sendable {
    /// A moment draws this many videos; "Show all N ›" opens the rest.
    static let shownPerMoment = 6
    /// Untouched this many days, a video to finish waits at the end, closed.
    static let waitingDays = 30

    /// Newest first, as `TakeLibraryFilter.videos` returns them.
    let toFinish: [TakeVideo]
    let shared: [TakeVideo]
    /// To finish and untouched since `waitingSince`.
    let waiting: [TakeVideo]
    let waitingSince: Date
    private let now: Date
    private let calendar: Calendar
    private let waitingIDs: Set<String>

    /// - Parameter touched: when the video was last worked on: its newest recording, or a later save of its edit.
    init(videos: [TakeVideo], now: Date, calendar: Calendar = .current, touched: (TakeVideo) -> Date? = { $0.latest?.recordedAt }) {
        self.now = now
        self.calendar = calendar
        toFinish = videos.filter { TakeShelf.toFinish.holds($0) }
        shared = videos.filter { TakeShelf.shared.holds($0) }
        let since = calendar.date(byAdding: .day, value: -Self.waitingDays, to: now) ?? now
        waitingSince = since
        waiting = toFinish.filter { (touched($0) ?? .distantPast) < since }
        waitingIDs = Set(waiting.map(\.id))
    }

    func count(of shelf: TakeShelf) -> Int {
        shelf == .toFinish ? toFinish.count : shared.count
    }

    /// The videos of a moment that are still moving (the waiting ones are under Waiting over a month).
    func videos(at moment: TakeMoment) -> [TakeVideo] {
        toFinish.filter { TakeMoment($0) == moment && !waitingIDs.contains($0.id) }
    }

    /// To finish: each moment that has a video, then Waiting over a month when something waits.
    var toFinishBlocks: [TakesBlock] {
        let moments = TakeMoment.allCases.compactMap { moment -> TakesBlock? in
            let videos = videos(at: moment)
            guard !videos.isEmpty else { return nil }
            return TakesBlock(kind: .moment(moment), videos: Array(videos.prefix(Self.shownPerMoment)), total: videos.count)
        }
        guard !waiting.isEmpty else { return moments }
        return moments + [TakesBlock(kind: .waiting(since: waitingSince), videos: [], total: waiting.count)]
    }

    /// Shared, by the date of each video's newest recording.
    var sharedBlocks: [TakesBlock] {
        TakeLibraryFilter().sections(of: shared, now: now, calendar: calendar).map { section in
            TakesBlock(kind: .day(section.day), videos: section.videos, total: section.videos.count)
        }
    }

    /// A moment, or every waiting video, on its own screen: all of them.
    func blocks(for focus: TakesFocus) -> [TakesBlock] {
        switch focus {
        case .moment(let moment):
            let videos = videos(at: moment)
            return videos.isEmpty ? [] : [TakesBlock(kind: .moment(moment), videos: videos, total: videos.count)]
        case .waiting:
            return waiting.isEmpty ? [] : [TakesBlock(kind: .waiting(since: waitingSince), videos: waiting, total: waiting.count)]
        }
    }

    /// Where a video is drawn: its half, and the screen of its own it is on when the half doesn't draw it (past the six its moment shows, or
    /// waiting over a month, which draws no cards). Nil when the filters leave it out.
    func place(of videoID: String) -> (shelf: TakeShelf, focus: TakesFocus?)? {
        if shared.contains(where: { $0.id == videoID }) { return (.shared, nil) }
        guard let video = toFinish.first(where: { $0.id == videoID }) else { return nil }
        if waitingIDs.contains(videoID) { return (.toFinish, .waiting) }
        guard let moment = TakeMoment(video) else { return (.toFinish, nil) }
        let drawn = videos(at: moment).prefix(Self.shownPerMoment).contains { $0.id == videoID }
        return (.toFinish, drawn ? nil : .moment(moment))
    }

    /// The titles holding `query` (any case, any accent), in To finish and in Shared: the section says where each one is.
    func searchBlocks(_ query: String) -> [TakesBlock] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return TakeShelf.allCases.compactMap { shelf in
            let found = (shelf == .toFinish ? toFinish : shared).filter { $0.title.localizedStandardContains(query) }
            return found.isEmpty ? nil : TakesBlock(kind: .search(shelf), videos: found, total: found.count)
        }
    }
}
