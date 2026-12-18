//
//  Palette+Camera.swift
//  Cue Studio
//

import SwiftUI

extension Palette {
    /// Over the camera and the prompter: the recorded frame, the safe zone, the reading line, the platform's recommendation and the REC pill.
    enum Camera {
        /// Darkens the screen outside the recorded frame.
        static let frameMask = Color.black.opacity(0.6)

        /// The picture darkened under the Selfie navigation bar (`CameraBarShade`; preview only, never recorded), so its glass (Close,
        /// Selfie | Studio, the network chip, the take's title) and the words on it read over the brightest scene, a white wall
        /// (`PaletteContrastTests.theBarReadsOverAWhiteWall`; measured on the capture over white, 18/12/2026).
        static let barShade = Color.black.opacity(0.62)

        /// The night glass's tint on the recorder's glass over the camera: the control sheet (and its row while recording) and the take's
        /// title in the bar. Dark enough that `ink2` and `accText` read 4.5:1 on it over a white wall; the light tint it had (15%) let a
        /// white scene show through at 2.3:1 (18/12/2026).
        static let controlGlass = Palette.glassBase.opacity(0.78)

        /// Hairlines at the edges of the recorded frame.
        static let frameEdge = Color.white.opacity(0.45)
        /// "16:9 · ONLY THE FRAME IS RECORDED" on the darkened part (`FrameMaskCaption`): white, over `frameMask` on the brightest feed.
        static let frameCaption = Color.white
        static let gridLine = Color.white.opacity(0.28)

        /// Safe zone: dashed outline of the clear area and its caption.
        static let safeZoneLine = Color.white.opacity(0.4)
        static let safeZoneLabel = Color.white.opacity(0.62)

        /// Soft glow around the Selfie reading line.
        static let readingLineGlow = Color(hex: 0xFFD60A, opacity: 0.45)

        /// Hairline around the Selfie script panel.
        static let panelBorder = Color.white.opacity(0.08)

        /// The platform's recommendation over the camera (smart, so violet): a gradient from the top
        /// left, a hairline rim, the icon's disc and its glyph. Its secondary lines are `aiTextStrong`.
        static let recommendationTop = Color(hex: 0x3E3096, opacity: 0.9)
        static let recommendationBottom = Color(hex: 0x1E1650, opacity: 0.9)
        static let recommendationRim = Color(hex: 0xC4B8FF, opacity: 0.45)
        static let recommendationShadow = Color(hex: 0x1E0F64, opacity: 0.5)
        static let recommendationIconFill = Color(hex: 0xC9BEFF, opacity: 0.2)
        static let recommendationIcon = Color(hex: 0xC9BEFF)

        /// The "● REC" pill: a 1 pt inset ring, a 6 pt red dot (`record`) and the label in `ink`.
        static let recPillRing = Color(hex: 0xE1E4F5, opacity: 0.22)
        static let recPillDot = Palette.record

        /// Settings › Prompter's preview: a stand-in for the camera behind the text window (a dim room with a warm light), so the window's
        /// darkness and blur read as they do over the real camera. Decorative; the text over it is measured on the window's own black.
        static let previewSceneTop = Color(hex: 0x2A2E3D)
        static let previewSceneBottom = Color(hex: 0x14161F)
        static let previewSceneLight = Color(hex: 0xC8936A, opacity: 0.55)
    }
}
