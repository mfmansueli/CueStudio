//
//  QuickEditViewModel+Escape.swift
//  Cue Studio
//

import Foundation

/// VoiceOver's escape in the editor (`QuickEditView`, `ScreenEscape`), one step back at a time, as the screen's own ways back go: full screen comes
/// back to the card, an open panel closes as ✓ does (the panel answers it first while the focus is in it), a picked item's or a track's tools give
/// the main tools back as ‹ does, and then the editor leaves as Back does. Nothing while a voice-over records (its Stop ends it).
extension QuickEditViewModel {
    /// Runs VoiceOver's escape.
    /// - Returns: how the creator left, when escape closed the editor (as Back's `finish(.back)`).
    func escape() -> EditorOutcome? {
        guard !audio.isRecordingVoiceOver else { return nil }
        if isFullScreen {
            toggleFullScreen()
            return nil
        }
        if panel != nil {
            closePanel()
            return nil
        }
        if toolbarContext != .main {
            leaveToolbarContext()
            return nil
        }
        return finish(.back)
    }
}
