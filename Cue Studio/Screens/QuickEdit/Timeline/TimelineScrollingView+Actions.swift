//
//  TimelineScrollingView+Actions.swift
//  Cue Studio
//

import Foundation

extension TimelineScrollingView {
    /// What the timeline asks of the editor.
    struct Actions {
        var scrub: (TimeInterval) -> Void = { _ in }
        var endScrub: () -> Void = {}
        var tap: (TimelineGeometry.Hit?) -> Void = { _ in }
        /// "+": what can be added now, and what was picked.
        var addSources: () -> [TimelineAddSource] = { [] }
        var addClip: (TimelineAddSource) -> Void = { _ in }
        var beginHandle: (TimelineGeometry.HandleTarget, [TimeInterval]) -> Void = { _, _ in }
        /// The edge moved by these edited seconds; returns the bubble, the content's shift and the time it stuck to, if any.
        var moveHandle: (TimeInterval) -> (label: String, compensation: TimeInterval, snap: TimeInterval?) = { _ in ("", 0, nil) }
        var endHandle: () -> Void = {}
        /// A clip held still: Reorder opens (CapCut's long-press).
        var holdClip: (UUID) -> Void = { _ in }
        /// A clip's right-click menu (`TimelineClipMenu`): Split, Duplicate or Delete on that clip.
        var clipAction: (UUID, EditorAction) -> Void = { _, _ in }
        var zoom: (CGFloat) -> Void = { _ in }
        /// VoiceOver.
        var nudge: (TimeInterval) -> Void = { _ in }
        var selectClipAtPlayhead: () -> Void = {}
        /// VoiceOver: the transition of the cut nearest to the playhead.
        var pickNearestCut: () -> Void = {}
        /// VoiceOver: the playhead to the next cut (true) or the one before.
        var jumpToCut: (Bool) -> Void = { _ in }
        var accessibilityValue: () -> String = { "" }
        /// VoiceOver, Switch Control, Voice Control: a bar moved or trimmed as a finger would (`TimelineBarMove`).
        var moveBar: (TimelineGeometry.ItemKind, UUID, TimelineBarMove) -> Void = { _, _, _ in }
        /// A finger dragging the timeline up or down, or ▾ settling: how far out every track is (nil once it rests).
        var reveal: (CGFloat?) -> Void = { _ in }
        /// Every track out, or the current one alone: a drag let go, or ▾ (the timeline then settles there by itself).
        var expandTracks: (Bool) -> Void = { _ in }
    }
}
