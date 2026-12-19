//
//  CleanUpEnd.swift
//  Cue Studio
//

import Foundation

/// Before you edit's Cut long pauses at the video's end (owner, 19/12/2026): the silence after the last sound of the take the edit
/// closes on, trimmed to `margin` after that sound, never into the voice. With "Stop when script ends" a take ends on about 5 s of
/// quiet; the video kept it. Pure, so Cut long pauses and the tests agree.
///
/// As at the start (`CleanUpStart`): the silence must be heard (a pause Clean up found running to where the edit ends), and the last
/// word's time from the transcript only moves the new end later, never earlier. Only a take is trimmed (the edit's own, or another
/// take of the video in parts), never a video brought in from Photos (the creator's outro), and never under a text, photo or video that
/// ends in what would go. There's no row for it in Clean up: the start row is for the start only.
nonisolated enum CleanUpEnd {
    /// Less silence than this after the last sound: nothing to trim.
    static let minimumSilence: TimeInterval = 0.3
    /// Kept after the last sound.
    static let margin: TimeInterval = 0.5
    /// Less than this to trim isn't worth it.
    static let minimumTrim: TimeInterval = 0.1
    /// How near a heard silence or word must come to the end to count as reaching it.
    private static let tolerance: TimeInterval = 0.05

    struct Proposal: Equatable {
        /// The recording the edit closes on (nil: the take).
        let source: UUID?
        /// Where the edit's last clip ends now and would end, in seconds of that recording.
        let from: TimeInterval
        let to: TimeInterval
        /// What the edit loses at its end, in edited seconds.
        let saving: TimeInterval
        /// The pause Clean up heard running to the end.
        let pauseID: UUID
        /// Something the creator put on the end (a text, a photo or a video) ends in what would go: not trimmed.
        let keepsOutro: Bool
    }

    /// The trim the edit's end can take: `pauses` are Clean up's pause suggestions, `words` the words heard in the recording the
    /// edit closes on (none when not heard), `visualEnds` where each text, photo and video on the edit ends (edited seconds), and
    /// `isTake` whether a recording is a take.
    static func proposal(
        timeline: EditTimeline, pauses: [CleanUpSuggestion], words: [CaptionWord], visualEnds: [TimeInterval], isTake: (UUID?) -> Bool
    ) -> Proposal? {
        guard let last = timeline.segments.last, let quiet = closingPause(timeline: timeline, pauses: pauses, isTake: isTake) else { return nil }
        let end = last.sourceEnd
        let heard = words.sorted { $0.end < $1.end }.last { $0.start < end - tolerance }
        // Speech still under way where the edit ends: nothing to trim.
        if let heard, heard.end > end + tolerance { return nil }
        // The words Clean up heard around that silence (`CleanUpSuggestion.wordsAround`), there even when the edit keeps no transcript
        // yet (Before you edit): one said inside it, too soft for the loudness, keeps the end.
        if let around = quiet.wordsAround, around.start <= 0 || around.end < end - tolerance { return nil }
        let lastSound = max(quiet.heardSilence.start, heard?.end ?? 0, quiet.wordsAround?.start ?? 0)
        // A clip silent from its start is there for what it shows: it stays whole.
        guard lastSound > last.sourceStart + tolerance, end - lastSound >= minimumSilence else { return nil }
        let to = lastSound + margin
        guard end - to >= minimumTrim, to > last.sourceStart + EditTimeline.minimumClipDuration else { return nil }
        let saving = last.duration - last.editedOffset(forSource: to - last.sourceStart)
        let newEnd = timeline.editedDuration - saving
        let keepsOutro = visualEnds.contains { $0 > newEnd + 0.01 }
        return Proposal(source: last.sourceID, from: end, to: to, saving: saving, pauseID: quiet.id, keepsOutro: keepsOutro)
    }

    /// The quiet the edit closes on: a pause of the take it ends on running across its end. Nil when it ends on speech or on a
    /// recording that isn't a take.
    static func closingPause(timeline: EditTimeline, pauses: [CleanUpSuggestion], isTake: (UUID?) -> Bool) -> CleanUpSuggestion? {
        guard let last = timeline.segments.last, isTake(last.sourceID) else { return nil }
        let end = last.sourceEnd
        return pauses
            .filter { $0.kind == .pause && $0.sourceID == last.sourceID }
            .first { $0.heardSilence.end >= end - tolerance && $0.heardSilence.start < end }
    }

    /// `timeline` ending at the proposal's `to`.
    static func trimmed(_ timeline: EditTimeline, to proposal: Proposal) -> EditTimeline? {
        var trimmed = timeline
        trimmed.trimEnd(to: proposal.to)
        return trimmed == timeline ? nil : trimmed
    }
}
