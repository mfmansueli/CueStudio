//
//  QuickEditViewModel+BarMoves.swift
//  Cue Studio
//

import Accessibility
import Foundation

/// A bar of the timeline moved or trimmed without a finger (`TimelineBarMove`: VoiceOver's actions on the bar, Switch Control, Voice Control), as
/// a finger's drag moves it: the same rules (a caption line stays on its clip and between its neighbors, a Blur area only trims, music keeps the
/// edit's own seconds), one undo step each, and where the bar is now said aloud. A locked bar stays and says so, with Unlock.
extension QuickEditViewModel {
    func move(_ kind: TimelineGeometry.ItemKind, _ id: UUID, _ move: TimelineBarMove) {
        guard isReady, !audio.isRecordingVoiceOver, TimelineBarMove.moves(for: kind, isLocked: false).contains(move),
              let bar = timelineBar(kind, id), !refusesMoving(bar.owner ?? bar.id) else { return }
        takePlayhead()
        player.pause()
        let playhead = min(max(0, player.currentTime), edit.editedDuration)
        beginChange()
        switch move {
        case .earlier: moveBar(bar, toStart: bar.span.start - TimelineBarMove.step)
        case .later: moveBar(bar, toStart: bar.span.start + TimelineBarMove.step)
        case .toPlayhead: moveBar(bar, toStart: playhead)
        case .startAtPlayhead: resizeBar(bar, edge: .start, to: playhead)
        case .endAtPlayhead: resizeBar(bar, edge: .end, to: playhead)
        }
        endChange()
        guard let now = timelineBar(kind, id) else { return }
        AccessibilityNotification.Announcement(DurationText.editorRange(now.span.start, now.span.end)).post()
    }
}
