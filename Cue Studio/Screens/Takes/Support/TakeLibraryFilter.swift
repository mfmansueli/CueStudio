//
//  TakeLibraryFilter.swift
//  Cue Studio
//

import Foundation

/// Builds the Takes library: takes grouped into videos (`TakeVideoKey`, each with its stage), filtered by the network they were recorded for
/// and by the stage picked in the pipeline, in sections by date (`TakeDay`). Pure, so it is
/// tested without files or the clock.
nonisolated struct TakeLibraryFilter: Hashable, Sendable {
    struct Section: Hashable, Identifiable, Sendable {
        let day: TakeDay
        let videos: [TakeVideo]

        var id: String { day.id }
    }

    /// Nil shows every platform.
    var platform: Platform?
    /// Nil shows every stage; tapping a stage in the pipeline filters to it, and again clears it.
    var stage: TakeStage?

    /// One video per script and network (`TakeVideoKey`), and one per freestyle recording, filed under the network its takes were recorded
    /// for. `hasDraft` says whether an edit is open on a take (it decides "In edit"); `script` gives a take's script as it is now (nil: the
    /// text its takes read), for a video recorded in parts (`TakeParts`).
    static func videos(
        from takes: [Take], hasDraft: (UUID) -> Bool = { _ in false }, script: (UUID) -> Script? = { _ in nil }
    ) -> [TakeVideo] {
        var order: [TakeVideoKey] = []
        var grouped: [TakeVideoKey: [Take]] = [:]
        for take in takes.sorted(by: { $0.recordedAt > $1.recordedAt }) {
            let key = take.videoKey
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(take)
        }
        return order.compactMap { key in
            guard let group = grouped[key]?.sorted(by: { $0.number > $1.number }), let first = group.first else { return nil }
            let title = first.isImported ? String(localized: "Imported video")
                : first.isFreestyle ? String(localized: "Freestyle recording") : first.scriptTitle
            let inParts = TakeParts(video: group, script: first.scriptID.flatMap(script))
            var video = TakeVideo(
                takes: group, title: title, platform: first.platform,
                stage: TakeStage(takes: group, hasDraft: hasDraft, parts: TakeStage.playing(inParts))
            )
            if let inParts, inParts.isInParts {
                video.parts = inParts.parts.map(\.take)
                video.partSeconds = inParts.seconds
                let toRecord = inParts.missing.filter { $0.heldBy.isEmpty }
                video.partsToRecord = toRecord.count
                video.segments = TakeVideo.segments(seconds: video.partSeconds, missingAt: toRecord.map(\.position))
            }
            return video
        }
    }

    /// The platform filter alone: what the pipeline counts, so its numbers don't change when a
    /// stage is picked.
    func onPlatform(_ videos: [TakeVideo]) -> [TakeVideo] {
        videos.filter { platform == nil || $0.platform == platform }
    }

    func apply(to videos: [TakeVideo]) -> [TakeVideo] {
        onPlatform(videos).filter { stage == nil || $0.stage == stage }
    }

    func sections(of videos: [TakeVideo], now: Date, calendar: Calendar = .current) -> [Section] {
        // A video goes under its newest recording: one part recorded today brings its video up.
        var order: [TakeDay] = []
        var byDay: [TakeDay: [TakeVideo]] = [:]
        for video in apply(to: videos) {
            guard let latest = video.latest else { continue }
            let day = TakeDay(date: latest.recordedAt, now: now, calendar: calendar)
            if byDay[day] == nil { order.append(day) }
            byDay[day, default: []].append(video)
        }
        return order.sorted { $0.rank < $1.rank }.map { Section(day: $0, videos: byDay[$0] ?? []) }
    }
}
