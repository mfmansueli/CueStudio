//
//  ReviewVideoFrame.swift
//  Cue Studio
//

import CoreGraphics

/// Where the take plays in its review: the player fills this size (aspect fill), so it is also what is cut. A 9:16 take fills a
/// screen narrower than itself (every iPhone: only its sides are trimmed, by design); on a wider screen (an iPad, upright or in
/// landscape) it would lose its top and bottom, so it fits instead, with black beside it, as the editor's full screen shows it. Other
/// frames show at their crop, as wide as the screen and never taller than it.
nonisolated enum ReviewVideoFrame {
    static func size(for aspect: AspectRatio, in container: CGSize) -> CGSize {
        guard container.width > 0, container.height > 0 else { return container }
        let ratio = aspect.widthOverHeight
        if aspect == .portrait, container.width / container.height <= ratio { return container }
        if container.width / container.height > ratio {
            return CGSize(width: (container.height * ratio).rounded(), height: container.height)
        }
        return CGSize(width: container.width, height: container.width / ratio)
    }
}
