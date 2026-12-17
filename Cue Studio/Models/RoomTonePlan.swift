//
//  RoomTonePlan.swift
//  Cue Studio
//

import Foundation

/// Where an export lays the room's own sound under a cut (the join lab, 17/12/2026): at a cut between two recordings (two takes, two
/// parts of a video) the sound dips for a moment so the cut never clicks, and that dip is a hole in the room (15.9 dB measured; with
/// the room's sound under it, 3.8 dB). The sound under it is made from each recording's own quiet (`RoomTone`): the pause Clean up
/// heard nearest to the cut, else the quietest moment of the sound near it, and goes from one room to the other across the dip. A cut
/// with no quiet on either side keeps its dip. A cut inside one recording keeps the plain cut with no dip
/// (`PauseJoin.quietJoins`), and a morphed cut needs none: its made frames replace frames of the pause, over the pause's own sound.
nonisolated enum RoomTonePlan {
    /// One side of a cut: its recording, the quiet Clean up heard nearest the cut (nil: found in the sound near `edge`, where the
    /// clip meets the cut, `quietest`), and the level it plays at.
    struct Side: Hashable, Sendable {
        let recording: UUID?
        let quiet: TimeSpan?
        let edge: TimeInterval
        let volume: Float
    }

    struct Join: Hashable, Sendable {
        /// The clip after the cut (`EditTimeline.segments`) and where the cut plays (seconds of the video).
        let index: Int
        let time: TimeInterval
        let before: Side
        let after: Side
    }

    /// The shortest pause read for a room's sound, after `margin` is taken off each end (away from the words).
    static let shortestQuiet: TimeInterval = 0.2
    static let margin: TimeInterval = 0.05
    /// The most of a pause read.
    static let longestQuiet: TimeInterval = 1

    /// The cuts of `edit` (as drawn for an export) between two recordings, heard on both sides, with no transition or fade of
    /// their own, each side with its recording's pause nearest to the cut when Clean up heard one.
    static func joins(in edit: TakeEdit) -> [Join] {
        let segments = edit.timeline.segments
        return segments.indices.dropFirst().compactMap { index in
            let before = segments[index - 1], after = segments[index]
            guard before.sourceID != after.sourceID, edit.timeline.transition(atJoin: index) == .hardCut,
                  !before.isMuted, !after.isMuted, before.volume > 0, after.volume > 0,
                  before.soundFadeOut <= 0, after.soundFadeIn <= 0 else { return nil }
            return Join(
                index: index, time: edit.timeline.editedStart(ofSegmentAt: index),
                before: Side(
                    recording: before.sourceID, quiet: quiet(in: before.sourceID, nearest: before.sourceEnd, suggestions: edit.suggestions),
                    edge: before.sourceEnd, volume: level(before)
                ),
                after: Side(
                    recording: after.sourceID, quiet: quiet(in: after.sourceID, nearest: after.sourceStart, suggestions: edit.suggestions),
                    edge: after.sourceStart, volume: level(after)
                )
            )
        }
    }

    /// How far from a cut the sound is searched for a quiet when Clean up heard none (seconds).
    static let searched: TimeInterval = 1.5
    /// A window is a quiet when its level is at most this share of the loud level around it (the 90th percentile).
    static let quietShare: Float = 0.25

    /// The start of the quietest run of `window` levels in `levels` (each a short stretch's RMS), when it is quiet enough against the
    /// loud ones around it to be the room and not a word; nil otherwise.
    static func quietest(in levels: [Float], window: Int) -> Int? {
        guard window > 0, levels.count >= window else { return nil }
        let loud = levels.sorted()[min(levels.count - 1, Int(Double(levels.count) * 0.9))]
        var sum = levels.prefix(window).reduce(0, +)
        var best = (start: 0, sum: sum)
        for start in stride(from: 1, through: levels.count - window, by: 1) {
            sum += levels[start + window - 1] - levels[start - 1]
            if sum < best.sum { best = (start, sum) }
        }
        return loud > 0 && best.sum / Float(window) <= loud * quietShare ? best.start : nil
    }

    private static func level(_ segment: EditSegment) -> Float {
        Float(min(max(segment.volume, EditSegment.volumeRange.lowerBound), EditSegment.volumeRange.upperBound))
    }

    /// The quiet of `recording` nearest to `time` (seconds of it): a pause Clean up heard there, whatever was done with it, kept
    /// `margin` away from the words and at most `longestQuiet` long.
    static func quiet(in recording: UUID?, nearest time: TimeInterval, suggestions: [CleanUpSuggestion]) -> TimeSpan? {
        let pauses = suggestions.compactMap { suggestion -> TimeSpan? in
            guard suggestion.kind == .pause, suggestion.sourceID == recording else { return nil }
            let heard = suggestion.span
            let inside = TimeSpan(start: heard.start + margin, end: heard.end - margin)
            guard inside.duration >= shortestQuiet else { return nil }
            let middle = (inside.start + inside.end) / 2, half = min(inside.duration, longestQuiet) / 2
            return TimeSpan(start: middle - half, end: middle + half)
        }
        func distance(_ span: TimeSpan) -> TimeInterval { max(0, span.start - time, time - span.end) }
        return pauses.min { distance($0) < distance($1) }
    }
}
