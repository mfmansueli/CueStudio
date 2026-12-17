//
//  Palette+Takes.swift
//  Cue Studio
//

import SwiftUI

extension Palette {
    /// Takes: thumbnails, posters and the badges over them, and the pipeline (6.2).
    enum Takes {
        /// The "shared" node of the pipeline: a lilac-dark disc (`#2A2160`).
        static let sharedNode = Color(hex: 0x2A2160)
        /// The yellow light behind the "Up next" card (`rgba(255,214,10,.14)`) and its edge (`.35`).
        static let upNextGlow = Color(hex: 0xFFD60A, opacity: 0.14)
        static let upNextRim = Color(hex: 0xFFD60A, opacity: 0.35)

        /// Behind the take review's panel (scrubber, title, stages, actions), over the playing video: dark enough that `ink2` reads 4.5:1
        /// over the brightest frame (`PaletteContrastTests`).
        static let reviewPanelScrim = Color.black.opacity(0.8)

        /// The dark well a take's thumbnail sits in, at its own frame.
        static let thumbnailWell = Color(hex: 0x0E0E10)

        /// Placeholder behind a take until its poster frame loads.
        static let thumbnailTop = Color(hex: 0x7A6250)
        static let thumbnailBottom = Color(hex: 0x2A211C)

        /// The dark glass pill over a poster (a stage).
        static let posterPill = Color(hex: 0x0E101C, opacity: 0.7)

        /// Behind the stage's tag on a poster ("PICK A TAKE ›"): darker than `posterPill`, so the green of READY reads 4.5:1 on its tag over
        /// the brightest frame (`PaletteContrastTests`; on `posterPill` it was 3.3:1 over white).
        static let stageTag = Color(hex: 0x0E101C, opacity: 0.86)

        /// The two cards peeking above a video with several whole takes, the nearer lighter (decorative: "3 takes" says it in words).
        static let stackNear = Color(hex: 0x666B8F)
        static let stackFar = Color(hex: 0x454966)

        /// Duration label over a thumbnail.
        static let durationBadge = Color.black.opacity(0.6)

        /// Behind white: the Share swipe action of a take in the list (Delete is `dangerFill`). 5.2:1 under white; the yellow it had
        /// before (`acc`) is 1.4:1.
        static let shareAction = Color(hex: 0x0A64F0)

        /// Tiles of the "Your takes" strip over the video.
        static let stripTile = Color(hex: 0x1F2236, opacity: 0.85)
    }
}
