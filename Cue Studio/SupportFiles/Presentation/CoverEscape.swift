//
//  CoverEscape.swift
//  Cue Studio
//

import Foundation

/// What VoiceOver's escape does on a full-screen cover (`ScreenEscape`): it closes it, as a sheet's swipe down does, unless the presented screen
/// decides, because its way out is more than closing (the recorder during a take, the editor's Back, Cancel that asks before discarding).
enum CoverEscape {
    /// Escape closes the cover.
    case dismisses
    /// The presented screen has its own `screenEscape`.
    case screenDecides
}
