//
//  SmoothingMoment.swift
//  Cue Studio
//

import Foundation

/// Which frame of which stretch of video Skin Smoothing is being asked for: the side of a dissolve it is on, the stretch (the compositor's instruction,
/// cut again at each jump cut, named by where it starts: `stretch(at:in:from:)`) and the time. A new stretch forgets the faces of the one before; the
/// same stretch carries them from frame to frame.
nonisolated struct SmoothingMoment {
    let stream: SkinSmoother.Stream
    let stretch: Double
    let time: TimeInterval

    /// The stretch a frame at `time` (composition seconds) of an instruction that starts at `start` and draws `timeline` belongs to: the
    /// instruction, from the last cut where a clip doesn't pick up where the one before it ended. One instruction can hold clips of the same
    /// recording drawn the same way, and after a jump cut the face is elsewhere or gone: what was found before it must not carry over.
    static func stretch(at time: TimeInterval, in timeline: EditTimeline, from start: TimeInterval) -> Double {
        var index = timeline.segmentIndex(atEdited: time)
        while index > 0, timeline.continuesFromPrevious(index) { index -= 1 }
        return max(start, timeline.editedStart(ofSegmentAt: index))
    }
}
