//
//  CaptionTimelineMapping.swift
//  Cue Studio
//

import Foundation

/// Maps source audio intervals into retained pieces, clamping both ends before applying speed.
/// Adjacent uninterrupted pieces share a window, so a harmless split cannot restart a caption.
nonisolated enum CaptionTimelineMapping {
    private struct Window {
        let id: UUID
        let sourceID: UUID?
        var span: TimeSpan
        let speed: Double
        /// A curved piece's curve (such a piece is a window of its own).
        let curve: SpeedCurve?
        let editedStart: Double

        func edited(_ source: Double) -> Double {
            guard let curve else { return editedStart + (source - span.start) / speed }
            return editedStart + curve.editedOffset(forSource: source - span.start, sourceLength: span.duration)
        }
    }

    /// Shortest part of a line (seconds of its recording) that shows after a cut.
    static let shortestShown: TimeInterval = 0.08

    /// A video laid over the take whose own voice is captioned (`MediaOverlay.captionsItsVoice`): where it shows, piece by piece.
    struct Voice: Equatable {
        let mediaID: UUID
        let pieces: [MediaPiece]
    }

    /// `cues` where they play in `timeline`. Lines of a video's own voice (`sourceID` its id) show where it shows, on its
    /// file's seconds; while it shows, the lines of the speech under it don't (they stay, for when it's moved or turned off).
    static func instances(_ cues: [CaptionCue], in timeline: EditTimeline, voices: [Voice] = []) -> [(line: CaptionCue, cueID: UUID)] {
        var windows: [Window] = []
        for (index, segment) in timeline.segments.enumerated() {
            if let last = windows.last, last.sourceID == segment.sourceID,
               abs(last.span.end - segment.sourceStart) < 0.000_001, last.speed == segment.speed, last.curve == nil, segment.speedCurve == nil {
                windows[windows.count - 1].span.end = segment.sourceEnd
            } else {
                windows.append(Window(id: segment.id, sourceID: segment.sourceID, span: segment.span, speed: segment.speed, curve: segment.speedCurve,
                                      editedStart: timeline.editedStart(ofSegmentAt: index)))
            }
        }
        let speechWindows = windows.count
        for voice in voices {
            for (index, piece) in voice.pieces.enumerated() {
                windows.append(Window(
                    id: instanceID(voice.mediaID, UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(index % 256)))),
                    sourceID: voice.mediaID, span: TimeSpan(start: piece.fileStart, end: piece.fileEnd), speed: 1, curve: nil,
                    editedStart: piece.edited.start
                ))
            }
        }
        let voiced = voices.flatMap { $0.pieces.map(\.edited) }
        var result: [(line: CaptionCue, cueID: UUID)] = []
        for cue in cues {
            var first = true
            for (index, window) in windows.enumerated() where window.sourceID == cue.sourceID && window.span.overlaps(cue.span) {
                guard var mapped = mapped(cue, into: window) else { continue }
                // The speech under a captioned video doesn't show while it does.
                if index < speechWindows, voiced.contains(where: { $0.contains(mapped.start) }) { continue }
                if !first { mapped.id = instanceID(cue.id, window.id) }
                first = false
                result.append((mapped, cue.id))
            }
        }
        return oneAtATime(result.sorted { $0.line.start < $1.line.start })
    }

    /// `lines`, in order, never two on the screen: a line leaves as the next one comes in. The times a recognizer gives can cross by a
    /// few hundredths (the last word of a line still going as the next line's first one starts), and so can lines of two recordings or
    /// of an older edit; both were drawn in the same place, one over the other (a creator, 16/12/2026). Lines that start together share
    /// the time, so none is lost.
    private static func oneAtATime(_ lines: [(line: CaptionCue, cueID: UUID)]) -> [(line: CaptionCue, cueID: UUID)] {
        var lines = lines
        for index in lines.indices.dropFirst() {
            let line = lines[index - 1].line
            let next = lines[index].line
            guard next.start < line.end else { continue }
            let shortest = min(CaptionCue.minimumDuration, (max(line.end, next.end) - line.start) / 2)
            let change = max(next.start, line.start + shortest)
            lines[index - 1].line = clamped(line, to: TimeSpan(start: line.start, end: change))
            lines[index].line = clamped(next, to: TimeSpan(start: change, end: max(next.end, min(line.end, change + shortest))))
        }
        return lines
    }

    /// `cue` shown during `span`, its words inside it.
    private static func clamped(_ cue: CaptionCue, to span: TimeSpan) -> CaptionCue {
        var clamped = cue
        clamped.start = span.start
        clamped.end = span.end
        clamped.words = cue.words.map { word in
            let start = min(max(word.start, span.start), span.end)
            return CaptionWord(text: word.text, start: start, end: min(max(word.end, start), span.end), isEstimated: word.isEstimated)
        }
        return clamped
    }

    private static func mapped(_ cue: CaptionCue, into window: Window) -> CaptionCue? {
        let start = max(cue.start, window.span.start)
        let end = min(cue.end, window.span.end)
        // A sliver left at a cut isn't a line anyone can read: it doesn't show.
        guard end - start >= shortestShown else { return nil }
        var mapped = cue
        mapped.start = window.edited(start)
        mapped.end = window.edited(end)
        if !cue.hasWordTiming, start > cue.start || end < cue.end {
            // The retained time is known, but which words survive a partial segment isn't.
            // Keep the source intact and explicitly ask for review instead of inventing alignment.
            mapped.needsTimingReview = true
        }
        if !cue.words.isEmpty {
            let kept = cue.words.enumerated().compactMap { place, word -> (place: Int, word: CaptionWord)? in
                let middle = (word.start + word.end) / 2
                // Estimated words have only a segment interval: no invented word boundary.
                guard word.isEstimated || window.span.contains(middle) else { return nil }
                let from = max(start, word.start)
                let until = min(end, word.end)
                guard until > from else { return nil }
                return (place, CaptionWord(text: word.text, start: window.edited(from), end: window.edited(until), isEstimated: word.isEstimated))
            }
            let words = kept.map(\.word)
            guard let first = words.first, let last = words.last else { return nil }
            mapped.words = words
            if words.count != cue.words.count {
                mapped.text = CaptionText.joined(words.map(\.text))
                // The marked words that survive the cut keep their marks, counted among the words that are left.
                let matchesText = cue.words.map(\.text) == CaptionText.words(in: cue.text)
                mapped.setMarks { marks in matchesText ? Set(kept.enumerated().filter { marks.contains($0.element.place) }.map(\.offset)) : [] }
            }
            // A cut through the line leaves it the time of the words it kept; a whole line keeps its own time, so a line stretched
            // by hand past its words shows that long (owner, 08/11/2026: the words keep their sync).
            if start > cue.start || end < cue.end {
                mapped.start = max(mapped.start, first.start)
                mapped.end = min(mapped.end, last.end)
            }
        }
        return mapped.end > mapped.start ? mapped : nil
    }

    private static func instanceID(_ cue: UUID, _ piece: UUID) -> UUID {
        let a = cue.uuid
        let b = piece.uuid
        return UUID(uuid: (
            a.0 ^ b.0, a.1 ^ b.1, a.2 ^ b.2, a.3 ^ b.3, a.4 ^ b.4, a.5 ^ b.5, a.6 ^ b.6, a.7 ^ b.7,
            a.8 ^ b.8, a.9 ^ b.9, a.10 ^ b.10, a.11 ^ b.11, a.12 ^ b.12, a.13 ^ b.13, a.14 ^ b.14, a.15 ^ b.15
        ))
    }
}
