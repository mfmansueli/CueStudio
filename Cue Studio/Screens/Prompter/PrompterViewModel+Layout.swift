//
//  PrompterViewModel+Layout.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// The Selfie screen's geometry — recorded frame, safe zone, reading line and text window — worked
/// out from what the screen measured and the creator's settings, plus the Display › Layout actions.
extension PrompterViewModel {
    // MARK: - Geometry

    /// The recorded frame on screen. Follows the real preview layer once the camera runs.
    var frameGeometry: FrameGeometry {
        let camera = session.camera
        let landscape = screenMetrics.cameraImageIsLandscape
        return FrameGeometry(
            sensorRect: screenMetrics.videoRect
                ?? FrameGeometry.sensorRect(in: screenMetrics.screen, fillsScreen: session.fillsScreen, landscape: landscape),
            aspect: camera.aspect,
            resolution: camera.resolution,
            landscape: landscape
        )
    }

    /// What the screen measured, with the lens beside the screen only while the front camera is the one in use: the rear camera reads
    /// under the top bar, wherever the front lens is.
    var readingMetrics: SelfieScreenMetrics {
        var metrics = screenMetrics
        if !session.camera.lens.isFront { metrics.lensSide = nil }
        return metrics
    }

    var readingLayout: ReadingLayout {
        if isPractice { return ReadingLayout(practiceScreen: screenMetrics.screen) }
        let prompter = session.prompter
        return ReadingLayout(
            metrics: readingMetrics,
            lineOffset: prompter.readingLineOffset,
            windowHeight: prompter.textWindowHeight,
            readingWidth: prompter.readingWidth,
            isRecording: isRecording
        )
    }

    /// What a sheet must leave in sight, from the top of the screen: the bottom of the Selfie text window, or in Studio a line under
    /// the reading line (the words being read). Nil without a script.
    var textWindowBottom: CGFloat? {
        guard hasScript else { return nil }
        switch mode {
        case .selfie:
            return readingLayout.windowRect.maxY
        case .studio:
            guard let frame = studioTextFrame else { return nil }
            return frame.minY + CGFloat(session.prompter.guidePosition) * frame.height + CGFloat(lineHeight)
        }
    }

    // MARK: - Safe zone

    /// The zone for this frame: Custom while the creator picked it in Aa › Window, else the recording's network (`platform`, also
    /// freestyle), else Reels (9:16) or LinkedIn (4:5). None for horizontal video.
    var safeZone: SafeZoneChoice? {
        SafeZoneChoice.resolve(pick: session.safeZonePick, network: platform, aspect: session.camera.aspect, rules: rules.rules)
    }

    /// The zone the recording's network gives this frame, which Aa › Window offers beside Custom; nil when only Custom fits (1:1).
    var networkSafeZone: SafeZoneChoice? {
        let zone = SafeZoneChoice.resolve(pick: nil, network: platform, aspect: session.camera.aspect, rules: rules.rules)
        return zone == .custom ? nil : zone
    }

    /// The part of the frame the zone leaves clear, on screen.
    var safeZoneContentRect: CGRect? {
        guard let safeZone else { return nil }
        let geometry = frameGeometry
        switch safeZone {
        case .platform(let platform):
            guard let preset = rules.rules.safeZone(for: platform) else { return nil }
            return geometry.toScreen(preset.recommendedContentRect, in: preset.videoSize)
        case .custom:
            return geometry.toScreen(session.prompter.customSafeZone.unitContentRect, in: CGSize(width: 1, height: 1))
        }
    }

    /// Shown unless turned off.
    var showsSafeZone: Bool {
        session.camera.showsSafeZones && safeZone != nil
    }

    // MARK: - Orientation

    /// From the countdown to the end of the take the interface keeps its orientation: the file keeps the one the take started in
    /// (`InterfaceOrientationLock`). Studio's countdown only plays the text, so it doesn't hold it.
    var locksOrientation: Bool {
        mode == .selfie && reviewingTake == nil && (countdown != nil || isStartingTake || isRecording)
    }

    // MARK: - Recording bar

    /// Recording with the compact bar: the whole one is back for a few seconds after a tap.
    var showsCompactBar: Bool { isRecording && !bar.isExpanded }

    /// The reading line as a fraction of the screen's height, 0.10 to 0.50 (the pinch on the right edge moves it).
    var readingLineFraction: Double {
        let screen = screenMetrics.screen
        guard screen.height > 0 else { return PrompterSettings.defaultReadingLine }
        return Double(readingLayout.lineY / screen.height)
    }

    /// The pinch: the line goes to `fraction` of the screen's height, within reach.
    func moveReadingLine(toFraction fraction: Double) {
        let clamped = min(PrompterSettings.readingLineRange.upperBound, max(PrompterSettings.readingLineRange.lowerBound, fraction))
        moveReadingLine(toY: CGFloat(clamped) * screenMetrics.screen.height)
    }

    // MARK: - Layout actions

    /// Dragging the handle: the line goes to `y` (in screen points), within reach.
    func moveReadingLine(toY y: CGFloat) {
        session.prompter.readingLineOffset = readingLayout.offset(forLineAt: y)
    }

    /// ↑ / ↓ in Display: a few points at a time.
    func nudgeReadingLine(by delta: CGFloat) {
        let layout = readingLayout
        session.prompter.readingLineOffset = layout.offset(forLineAt: layout.lineY + delta)
    }

    /// Dragging the window's corner: its size is the one the drag started from, moved by `translation`.
    /// Like the rest of the layout it changes for this take only; Creator Setup keeps the defaults.
    @discardableResult
    func resizeTextWindow(from start: (width: Double, height: Double), by translation: CGSize) -> TextWindowResize {
        let prompter = session.prompter.heldToSelfie
        let resize = TextWindowResize(
            startWidth: start.width,
            startHeight: start.height,
            translation: translation,
            screenWidth: screenMetrics.screen.width,
            lineHeight: CGFloat(prompter.size * prompter.lineSpacing),
            lensSide: readingLayout.lensSide
        )
        session.prompter.readingWidth = resize.width
        session.prompter.textWindowHeight = resize.height
        return resize
    }

    /// One line taller or shorter, from VoiceOver.
    func nudgeTextWindowHeight(byLines lines: Int) {
        let prompter = session.prompter.heldToSelfie
        let range = PrompterSettings.textWindowHeightRange
        let line = prompter.size * prompter.lineSpacing
        session.prompter.textWindowHeight = min(range.upperBound, max(range.lowerBound, prompter.textWindowHeight + Double(lines) * line))
    }

    /// Double-tap on the corner: the window's own size back to the first one (an iPad's on a regular-width screen).
    func resetTextWindow(regularWidth: Bool = false) {
        let first = PrompterSettings.firstUse(regularWidth: regularWidth)
        session.prompter.readingWidth = first.readingWidth
        session.prompter.textWindowHeight = first.textWindowHeight
        toast.show(String(localized: "Text window reset"))
    }

    /// The corner handle is there while the window can be changed: not while recording or with a sheet open.
    var showsTextWindowHandle: Bool {
        hasScript && mode == .selfie && !isRecording && sheet == nil
    }

    /// The preview layer reports where it drew the camera image.
    func cameraImageMoved(to rect: CGRect) {
        measured { $0.videoRect = rect }
    }

    // MARK: - Selfie layout state

    /// The size of the screen. As the recorder opens, iOS 27.0 can lay it out once with no size at all: the text was then measured as one letter
    /// a line, eleven times its height, and that height stayed, so Steady ran past the whole script in three seconds (17/12/2026).
    func screenMeasured(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        measured { $0.screen = size }
    }

    /// Applies what the Selfie screen measured, only when something changed.
    func measured(_ update: (inout SelfieScreenMetrics) -> Void) {
        var metrics = screenMetrics
        update(&metrics)
        guard metrics != screenMetrics else { return }
        screenMetrics = metrics
    }
}
