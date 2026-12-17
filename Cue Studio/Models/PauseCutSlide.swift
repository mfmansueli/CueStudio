//
//  PauseCutSlide.swift
//  Cue Studio
//

import Foundation

/// Where inside a pause cut out of a take an export cuts (the join lab's frame picker, `CutFramePicker`, 17/12/2026: a small GO,
/// it helps while the head stays still). The cut slides, both edges by the same amount, so the silence kept is the one the
/// punctuation decided (`PauseJoin`) and nothing after the cut moves in the video: captions, texts and music keep their times. It
/// slides to where the face is most alike on both sides with the eyes open; a pause with no face keeps its cut.
nonisolated enum PauseCutSlide {
    /// A pause cut the export may slide.
    struct Room: Hashable, Sendable {
        /// The clip after the cut (`EditTimeline.segments`).
        let index: Int
        /// The recording both sides play (nil: the take).
        let recording: UUID?
        /// Where the clip before the cut ends and the one after starts, in seconds of the recording.
        let end: TimeInterval
        let start: TimeInterval
        /// The slides tried (seconds, both edges by the same), whole frames from none: the frames each side would show.
        let offsets: [TimeInterval]
    }

    /// The farthest a cut slides either way: a few frames, so a pause is read quickly (the lab's picker cost 0.07–0.10 s more
    /// pause when it chose the gap itself; here it never does).
    static let reach: TimeInterval = 0.1
    /// How far inside the silence a slid edge stays: a cut at a pause has no dip, so it must never land on a word.
    static let margin: TimeInterval = 0.05
    /// The most pause cuts an export reads (in the order they play; the rest keep their cut): each costs 14 frames of Vision.
    static let limit = 40

    /// The pause cuts of `edit` (as drawn for an export) and how far each may slide at `frameRate`: within the silence around it
    /// (`PauseJoin.silence`, `margin` inside it), keeping both clips, never past `reach`. Cuts with nowhere to go aren't listed; past
    /// `limit`, none.
    static func rooms(in edit: TakeEdit, frameRate: Double) -> [Room] {
        guard frameRate > 0 else { return [] }
        let segments = edit.timeline.segments
        let frame = 1 / frameRate
        let shortest = EditTimeline.minimumClipDuration
        let rooms: [Room] = PauseJoin.quietJoins(in: edit.timeline, suggestions: edit.suggestions).sorted().compactMap { index in
            let before = segments[index - 1], after = segments[index]
            guard !before.changesSpeed, !after.changesSpeed, edit.timeline.transition(atJoin: index) == .hardCut,
                  let silence = PauseJoin.silence(between: before, and: after, in: edit.suggestions) else { return nil }
            let earliest = max(silence.start + margin - before.sourceEnd, before.sourceStart + shortest - before.sourceEnd, -reach)
            let latest = min(silence.end - margin - after.sourceStart, after.sourceEnd - shortest - after.sourceStart, reach)
            guard earliest <= 0, latest >= 0 else { return nil }
            let first = Int((earliest / frame - 0.000_1).rounded(.up)), last = Int((latest / frame + 0.000_1).rounded(.down))
            guard first < 0 || last > 0 else { return nil }
            let offsets = (min(first, 0)...max(last, 0)).map { Double($0) * frame }
            return Room(index: index, recording: before.sourceID, end: before.sourceEnd, start: after.sourceStart, offsets: offsets)
        }
        return Array(rooms.prefix(limit))
    }

    /// The slide whose two frames (`ends[i]` the last shown before the cut, `starts[i]` the first after, for `room.offsets[i]`)
    /// show the most alike face with open eyes (`CutFramePicker`); nil without a face.
    static func best(in room: Room, ends: [JoinFace?], starts: [JoinFace?], usualEyes: Double) -> TimeInterval? {
        guard ends.count == room.offsets.count, starts.count == room.offsets.count else { return nil }
        let endCandidates = zip(room.offsets, ends).map { CutFramePicker.Candidate(time: room.end + $0, face: $1) }
        let startCandidates = zip(room.offsets, starts).map { CutFramePicker.Candidate(time: room.start + $0, face: $1) }
        // The silence kept is (end slide) − (start slide): only the pairs that slide both edges the same keep it.
        let choice = CutFramePicker.pick(
            ends: endCandidates, starts: startCandidates, usualEyes: usualEyes,
            pause: TimeSpan(start: room.end, end: room.start), kept: -0.000_1...0.000_1
        )
        return choice.map { room.offsets[$0.end] }
    }

    /// `edit` with each cut slid (`slides`, seconds by clip index): both clips' edges and the cut it records move together, so the
    /// join stays a pause cut (`PauseJoin.quietJoins`). A slide that can't be made exactly is left out.
    static func applying(_ slides: [Int: TimeInterval], to edit: TakeEdit) -> TakeEdit {
        var slid = edit
        for (index, offset) in slides.sorted(by: { $0.key < $1.key }) where abs(offset) > 0.000_5 {
            let segments = slid.timeline.segments
            guard index > 0, index < segments.count,
                  let cut = PauseJoin.cutPause(between: segments[index - 1], and: segments[index], in: slid.suggestions) else { continue }
            let before = segments[index - 1], after = segments[index]
            var timeline = slid.timeline
            // Moving later, the clip after makes room first; earlier, the clip before.
            let moved = offset > 0
                ? timeline.trimSegment(id: after.id, edge: .start, toSource: after.sourceStart + offset)
                    && timeline.trimSegment(id: before.id, edge: .end, toSource: before.sourceEnd + offset)
                : timeline.trimSegment(id: before.id, edge: .end, toSource: before.sourceEnd + offset)
                    && timeline.trimSegment(id: after.id, edge: .start, toSource: after.sourceStart + offset)
            let now = timeline.segments
            guard moved, abs(now[index - 1].sourceEnd - (before.sourceEnd + offset)) < 0.000_1,
                  abs(now[index].sourceStart - (after.sourceStart + offset)) < 0.000_1 else { continue }
            slid.timeline = timeline
            let removed = slid.suggestions[cut].removedSpan ?? slid.suggestions[cut].span
            slid.suggestions[cut].removedSpan = TimeSpan(start: removed.start + offset, end: removed.end + offset)
        }
        return slid
    }
}
