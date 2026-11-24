//
//  TimelineBarMove.swift
//  Cue Studio
//

import Foundation

/// What a bar of the timeline does without a finger (VoiceOver's actions, Switch Control's menu, Voice Control's "Show actions"), where a finger
/// drags its body or its ends: a tenth of a second earlier or later, its start to the playhead (its length kept), or one of its ends trimmed to
/// the playhead. Move the playhead first (the timeline's swipes up and down, Next cut, the frame steps under the preview), then the bar.
nonisolated enum TimelineBarMove: CaseIterable, Sendable {
    case toPlayhead
    case startAtPlayhead
    case endAtPlayhead
    case earlier
    case later

    /// A tenth of a second, as Captions › Select moves lines.
    static let step: TimeInterval = 0.1

    /// The action's name.
    var label: String {
        switch self {
        case .toPlayhead: String(localized: "Move to playhead", comment: "VoiceOver action on a timeline bar: its start goes to the playhead, its length kept")
        case .startAtPlayhead: String(localized: "Start at playhead", comment: "VoiceOver action on a timeline bar: its start is trimmed to the playhead")
        case .endAtPlayhead: String(localized: "End at playhead", comment: "VoiceOver action on a timeline bar: its end is trimmed to the playhead")
        case .earlier: String(localized: "Move earlier")
        case .later: String(localized: "Move later")
        }
    }

    /// What a bar of `kind` can do: a locked one nothing (it keeps its place), a Blur area only its ends (it stays on what it covers), the voice-over
    /// being recorded nothing; anything else all of it, as under a finger.
    static func moves(for kind: TimelineGeometry.ItemKind, isLocked: Bool) -> [TimelineBarMove] {
        guard !isLocked else { return [] }
        switch kind {
        case .recording: return []
        case .blur: return [.startAtPlayhead, .endAtPlayhead]
        case .text, .media, .caption, .music, .voiceOver: return allCases
        }
    }
}
