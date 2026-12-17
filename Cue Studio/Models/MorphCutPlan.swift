//
//  MorphCutPlan.swift
//  Cue Studio
//

import CoreGraphics
import Foundation
import ImageIO

/// Where an export morphs a cut instead of jumping (the join lab on the 15 Pro, 17/12/2026, `reports/plano-1-0-3/join-lab`): a pause cut
/// out inside one recording (`PauseJoin.quietJoins`: Clean up's silences, Auto edit, Cut long pauses), the same clip on both sides (no
/// transition, the same look, zoom, speed and frame), and enough of the pause kept on both sides that the `count` frames it replaces
/// show silence: a morph never covers moving lips. The edit's length never changes: the frames around the cut are made from the real
/// frames just outside them, so captions, texts and music keep their times. Never between two recordings (0 of 7 passed in the lab)
/// and never above 1080p (the frame processors refuse 4K; a 4K export keeps the plain cut). Whether a join really morphs is decided
/// when the video is written, by the picture (`MorphCutGate`), for at most `limit` joins (each costs about 0.85 s on a 15 Pro).
nonisolated enum MorphCutPlan {
    /// A join that may morph: the frames it replaces and the real frames they're made from.
    struct Join: Hashable, Sendable {
        /// The clip after the cut (`EditTimeline.segments`).
        let index: Int
        /// The recording both sides play (nil: the take).
        let recording: UUID?
        /// The first frame replaced (composition frame number at `frameRate`); `MorphCutPlan.count` of them.
        let firstFrame: Int
        /// The real frames just before and just after the ones replaced, in seconds of the recording.
        let before: TimeInterval
        let after: TimeInterval

        var frames: Range<Int> { firstFrame..<(firstFrame + MorphCutPlan.count) }
    }

    /// Frames made at each morphed join: three before the cut and three after.
    static let count = 6
    /// The most joins an export morphs; the rest keep the plain cut (about 9 s more for a minute's export with many cuts).
    static let limit = 15
    /// The largest short side, of the export and of the recording, a morph is made at.
    static let largestShortSide: Double = 1080

    /// Off: every cut stays plain, as in 1.0.2. In Debug, `-uiTestNoMorphCut` turns it off.
    static var isEnabled: Bool {
        #if DEBUG
        !CommandLine.arguments.contains("-uiTestNoMorphCut")
        #else
        true
        #endif
    }

    /// The joins of `edit` (as drawn for an export) that may morph, in the order they play. `shortSide` is the larger of each
    /// recording's short side and the export's (pixels): above `largestShortSide` either way, the cut stays plain. `frameRate` is
    /// the export's.
    static func joins(in edit: TakeEdit, frameRate: Double, shortSide: (UUID?) -> Double) -> [Join] {
        guard isEnabled, frameRate > 0 else { return [] }
        let segments = edit.timeline.segments
        let quiet = PauseJoin.quietJoins(in: edit.timeline, suggestions: edit.suggestions)
        let frame = 1 / frameRate
        var joins: [Join] = []
        for index in quiet.sorted() {
            let before = segments[index - 1], after = segments[index]
            guard looksTheSame(before, after), edit.timeline.transition(atJoin: index) == .hardCut,
                  shortSide(before.sourceID) <= largestShortSide,
                  let pause = speechAround(before, after, in: edit.suggestions) else { continue }
            let cut = edit.timeline.editedStart(ofSegmentAt: index)
            // The first frame showing the clip after the cut, and the frames replaced around it.
            let firstAfter = Int((cut * frameRate - 0.000_1).rounded(.up))
            let firstFrame = firstAfter - count / 2
            // Where each frame shows in its recording: before the cut, counted back from the clip's end; after it, on from its start.
            func source(ofFrame number: Int) -> TimeInterval {
                let time = Double(number) * frame
                return time < cut ? before.sourceEnd - (cut - time) : after.sourceStart + (time - cut)
            }
            let firstReplaced = source(ofFrame: firstFrame), lastReplaced = source(ofFrame: firstFrame + count - 1)
            let realBefore = source(ofFrame: firstFrame - 1), realAfter = source(ofFrame: firstFrame + count)
            // Every replaced frame in the silence (a frame lasts until the next), and the real ones inside their clips.
            guard firstReplaced >= pause.start, lastReplaced + frame <= pause.end,
                  realBefore >= before.sourceStart, realAfter < after.sourceEnd,
                  joins.last.map({ $0.frames.upperBound < firstFrame }) ?? true else { continue }
            joins.append(Join(index: index, recording: before.sourceID, firstFrame: firstFrame, before: realBefore, after: realAfter))
        }
        return joins
    }

    /// Both sides drawn the same way, so a frame made between them sits in either.
    private static func looksTheSame(_ before: EditSegment, _ after: EditSegment) -> Bool {
        before.sourceID == after.sourceID && !before.changesSpeed && !after.changesSpeed && !after.punchesInOnCut
            && before.zoom == after.zoom && before.zoomAmount == after.zoomAmount && before.look == after.look
            && before.stabilization == after.stabilization && before.quarterTurns == after.quarterTurns
            && before.isMirrored == after.isMirrored && before.crop == after.crop
            && before.animationOut == nil && after.animationIn == nil
    }

    /// Where the speech around the pause cut out between `before` and `after` stops and starts again (seconds of the recording):
    /// the words measured around it, else the pause as heard.
    private static func speechAround(_ before: EditSegment, _ after: EditSegment, in suggestions: [CleanUpSuggestion]) -> TimeSpan? {
        let cut = suggestions.first { suggestion in
            guard suggestion.kind == .pause, suggestion.status == .removed, suggestion.sourceID == before.sourceID else { return false }
            let removed = suggestion.removedSpan ?? suggestion.span
            return abs(before.sourceEnd - removed.start) < 0.002 && abs(after.sourceStart - removed.end) < 0.002
        }
        guard let cut else { return nil }
        return cut.wordsAround ?? cut.span
    }

    // MARK: - Pictures

    /// How a recording's stored frames turn upright, from its track's transform.
    static func orientation(of transform: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (transform.a.rounded(), transform.b.rounded(), transform.c.rounded(), transform.d.rounded()) {
        case (0, 1, -1, 0): .right
        case (0, -1, 1, 0): .left
        case (-1, 0, 0, -1): .down
        default: .up
        }
    }

    /// A box Vision found in the upright picture (0…1, origin bottom left) as a box of the stored frame (0…1, origin top left), where
    /// the optical flow is read.
    static func storedBox(_ upright: CGRect, orientation: CGImagePropertyOrientation) -> CGRect {
        // Upright, origin top left.
        let top = CGRect(x: upright.minX, y: 1 - upright.maxY, width: upright.width, height: upright.height)
        func stored(_ point: CGPoint) -> CGPoint {
            switch orientation {
            case .right: CGPoint(x: point.y, y: 1 - point.x)
            case .left: CGPoint(x: 1 - point.y, y: point.x)
            case .down: CGPoint(x: 1 - point.x, y: 1 - point.y)
            default: point
            }
        }
        let corners = [CGPoint(x: top.minX, y: top.minY), CGPoint(x: top.maxX, y: top.maxY)].map(stored)
        return CGRect(
            x: min(corners[0].x, corners[1].x), y: min(corners[0].y, corners[1].y),
            width: abs(corners[0].x - corners[1].x), height: abs(corners[0].y - corners[1].y)
        )
    }
}
