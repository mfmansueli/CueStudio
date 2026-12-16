//
//  SelfieScreenMetrics.swift
//  Cue Studio
//

import CoreGraphics

/// What the Selfie screen measured on this device, in points from the screen's top-left corner.
/// Until the first measurement it holds the design screen (iPhone 17, 402 × 874).
nonisolated struct SelfieScreenMetrics: Equatable, Sendable {
    var screen = CGSize(width: 402, height: 874)
    /// Top safe-area inset: status bar, Dynamic Island or notch.
    var topInset: CGFloat = 62
    /// Bottom of the top bar (close, Selfie | Studio, platform chip).
    var topBarBottom: CGFloat = 106
    /// Middle of the top bar's buttons (Selfie | Studio, or REC while recording), measured. The bar is taller than its buttons, so the
    /// text window starts under the buttons' glass (`topControlsBottom`), not under the bar.
    var topBarCenter: CGFloat?
    /// Top of the toolbar at the bottom.
    var toolbarTop: CGFloat = 628
    /// Top of a card over the toolbar before the take (the recommendation), while it shows: the text window ends above it, so the card
    /// never covers the words on a short screen.
    var cardTop: CGFloat?
    /// Where the preview layer draws the camera image, once the camera runs.
    var videoRect: CGRect?
    /// The front camera is beside the screen, at mid-height, on this side: an iPad whose camera is on the long edge, upright
    /// (`FrontCameraPlacement`). Nil when the lens is above the screen, as on every iPhone.
    var lensSide: FrontCameraPlacement.Side?

    /// Where the front camera sits. On an iPhone it's in the Dynamic Island or the notch, centered in the status bar area; beside the
    /// screen (`lensSide`) it's at mid-height. There is no API for the lens position, so this is the estimate the reading line is
    /// measured from.
    var lensY: CGFloat { lensSide == nil ? topInset / 2 : (screen.height / 2).rounded() }

    /// The camera's image is wider than tall: the interface is in landscape, where the image's long side lies across the screen. Read from
    /// the image itself once the preview draws it, from the screen's shape before (and with no camera, in the Simulator). Never from the
    /// angle it is turned by: the front camera of the iPhone 17, Air and later is mounted upright, so its upright image is at 0°, the angle
    /// of a landscape one on every other camera (an iPhone 18 Pro showed the recorder's picture in a small frame, 16/12/2026).
    var cameraImageIsLandscape: Bool {
        guard let videoRect, videoRect.width > 0, videoRect.height > 0 else { return screen.width > screen.height }
        return videoRect.width > videoRect.height
    }

    /// The height of the top bar's buttons (Liquid Glass, 44 pt), around the bar's middle.
    static let topBarButtonHeight: CGFloat = 44

    /// Bottom of the top bar's buttons as drawn, never below the bar; the bar's bottom until they are measured.
    var topControlsBottom: CGFloat {
        guard let topBarCenter else { return topBarBottom }
        return min(topBarBottom, topBarCenter + Self.topBarButtonHeight / 2)
    }
}
