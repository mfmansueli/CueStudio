//
//  TakeSwipe.swift
//  Cue Studio
//

import CoreGraphics

/// The swipe between takes over their video, in the take review and in the preview of a part's takes (`TryPreviewView`): a clear horizontal one
/// goes to the next take (left) or to the one before (right), in every language.
nonisolated enum TakeSwipe {
    /// 1 for the next take, -1 for the one before; nil when the drag is too short or goes up or down.
    static func neighbor(after translation: CGSize) -> Int? {
        guard abs(translation.width) > 60, abs(translation.width) > abs(translation.height) * 1.5 else { return nil }
        return translation.width < 0 ? 1 : -1
    }
}
