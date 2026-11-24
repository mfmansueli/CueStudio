//
//  TimelineBar.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// A bar of the timeline (a text, a photo or video, a Blur area, a caption line, music or a voice-over) as VoiceOver and Voice Control know it
/// (`TimelineScrollingView+Accessibility`): its own element, named by what it is, what it says and when it plays ("Music, Quiet Hours, 00:04.0
/// to 00:21.0"), picked when activated, with the moves a finger makes by dragging (`TimelineBarMove`). Pure, so the words are tested without a
/// screen.
nonisolated struct TimelineBar: Equatable, Sendable {
    let kind: TimelineGeometry.ItemKind
    let id: UUID
    /// What picking it picks: the bar's own item, or for one showing of a Blur area, the area.
    let pickedID: UUID
    /// What the bar says on it: a text's words, a caption line, the music's title; for a photo, a video or a voice-over, what it is.
    let title: String
    /// When it plays, in edited seconds.
    let span: TimeSpan
    let isSelected: Bool
    let isLocked: Bool
    /// Where it is drawn, in the content's points.
    let frame: CGRect

    /// What it is: "Music", "Caption", "Photo"…
    var kindName: String {
        switch kind {
        case .text: String(localized: "Text")
        case .media: title
        case .blur: String(localized: "Blur area")
        case .caption: String(localized: "Caption")
        case .music: String(localized: "Music")
        case .voiceOver: String(localized: "Voice-over")
        case .recording: String(localized: "Recording…")
        }
    }

    /// "Music, Quiet Hours, 00:04.0 to 00:21.0": what it is, what it says (when that is more than what it is) and when it plays.
    var label: String {
        var parts = [kindName]
        let words = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty, words != kindName { parts.append(words) }
        parts.append(DurationText.editorRange(span.start, span.end))
        return parts.joined(separator: ", ")
    }

    /// The names Voice Control answers to: what the bar says, then what it is.
    var inputLabels: [String] {
        let words = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty || words == kindName ? [kindName] : [words, kindName]
    }

    /// "Locked" while it keeps its place.
    var value: String? {
        isLocked ? String(localized: "Locked") : nil
    }

    /// What it does without a finger (none while locked).
    var moves: [TimelineBarMove] {
        TimelineBarMove.moves(for: kind, isLocked: isLocked)
    }
}

nonisolated extension TimelineGeometry {
    /// Every bar on the tracks shown, the voice-over being recorded aside and a track faded all the way out (coming out under a finger): track by
    /// track from the top, each in time.
    var bars: [TimelineBar] {
        let order = Dictionary(lanes.enumerated().map { ($0.element.lane, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var spans: [ItemKind: [UUID: TimeSpan]] = [:]
        let inputs: [(ItemKind, [ItemInput])] = [
            (.text, input.texts), (.media, input.media), (.blur, input.blurs), (.caption, input.captions), (.music, input.music),
            (.voiceOver, input.voiceOvers),
        ]
        for (kind, items) in inputs {
            spans[kind] = Dictionary(items.map { ($0.id, $0.span) }, uniquingKeysWith: { first, _ in first })
        }
        let bars: [TimelineBar] = items.compactMap { item in
            guard item.kind != .recording, item.opacity > 0, let span = spans[item.kind]?[item.id] else { return nil }
            return TimelineBar(
                kind: item.kind, id: item.id, pickedID: item.pickedID, title: item.label, span: span, isSelected: item.isSelected,
                isLocked: item.isLocked, frame: item.frame
            )
        }
        return bars.sorted { first, second in
            let firstLane = order[first.kind.lane] ?? .max
            let secondLane = order[second.kind.lane] ?? .max
            return firstLane == secondLane ? first.span.start < second.span.start : firstLane < secondLane
        }
    }
}
