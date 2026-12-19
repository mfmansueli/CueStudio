//
//  TakeLibraryFilter.swift
//  Cue Studio
//

import Foundation

/// Builds the Takes library: takes grouped into videos (`TakeVideoKey`, each with its stage), filtered by the network they were recorded
/// for, in sections by date (`TakeDay`). Pure, so it is tested without files or the clock.
nonisolated struct TakeLibraryFilter: Hashable, Sendable {
    struct Section: Hashable, Identifiable, Sendable {
        let day: TakeDay
        let videos: [TakeVideo]

        var id: String { day.id }
    }

    /// Nil shows every platform.
    var platform: Platform?

    /// One video per script and network (`TakeVideoKey`), and one per freestyle recording, filed under the network its takes were recorded
    /// for. `hasDraft` says whether an edit is open on a take (it decides "In edit"); `script` gives a take's script as it is now (nil: the
    /// text its takes read), for a video recorded in parts (`TakeParts`); `draftSeen`, the takes an edit open on a take has offered (its
    /// draft's `TakeEdit.partsSeen`), asked only of a video in parts apart with a draft; `finish`, how a finished video went out, asked only
    /// of one.
    static func videos(
        from takes: [Take], hasDraft: (UUID) -> Bool = { _ in false }, script: (UUID) -> Script? = { _ in nil },
        draftSeen: (UUID) -> [UUID]? = { _ in nil }, finish: ([Take]) -> TakeFinish? = { _ in nil }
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
            let text = first.scriptID.flatMap(script)
            let found = TakeParts(video: group, script: text)
            // One part so far shows as a video in parts, as the camera says it ("Part 1 is in."), never Ready to post.
            let lone = found?.isInParts == true ? nil : TakeParts.lonePart(video: group, script: text)
            let inParts = lone ?? found
            var video = TakeVideo(
                takes: group, title: title, platform: first.platform,
                stage: TakeStage(takes: group, hasDraft: hasDraft, parts: lone.map { $0.parts.map(\.take.id) } ?? TakeStage.playing(inParts))
            )
            video.isLonePart = lone != nil
            if let inParts, inParts.isInParts || lone != nil {
                video.parts = inParts.parts.map(\.take)
                video.partSeconds = inParts.seconds
                let toRecord = inParts.missing.filter { $0.heldBy.isEmpty }
                video.partsToRecord = toRecord.count
                video.segments = TakeVideo.segments(seconds: video.partSeconds, missingAt: toRecord.map(\.position))
            }
            // Played together in the editor and left with Back or Not yet: the draft has every part (owner, 19/12/2026).
            if video.isApart {
                let playing = video.parts.map(\.id)
                video.draftHoldsParts = group.contains { hasDraft($0.id) && TakeStage.holds(seen: draftSeen($0.id), on: $0.id, playing: playing) }
            }
            if video.stage == .shared { video.finish = finish(group) }
            return video
        }
    }

    func apply(to videos: [TakeVideo]) -> [TakeVideo] {
        videos.filter { platform == nil || $0.platform == platform }
    }

    func sections(of videos: [TakeVideo], now: Date, calendar: Calendar = .current) -> [Section] {
        // A finished video goes under the day it went out; one nothing is known of, under its newest recording.
        var order: [TakeDay] = []
        var byDay: [TakeDay: [TakeVideo]] = [:]
        for video in apply(to: videos) {
            guard let date = video.filedAt else { continue }
            let day = TakeDay(date: date, now: now, calendar: calendar)
            if byDay[day] == nil { order.append(day) }
            byDay[day, default: []].append(video)
        }
        return order.sorted { $0.rank < $1.rank }.map { Section(day: $0, videos: byDay[$0] ?? []) }
    }
}
