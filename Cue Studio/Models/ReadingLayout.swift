//
//  ReadingLayout.swift
//  Cue Studio
//

import CoreGraphics

/// Where the Selfie reading line and text window sit. They are two layers with their own state —
/// the line stays put and the text scrolls past it; the window only follows the line — tied by
/// one layout rule: the line sits about a quarter of the way down the window, so the next
/// sentences show below it. Where Cue places them (the creator hasn't moved the line), the line sits just under the lens and the window
/// starts right under the top bar's buttons, with the front camera or the rear one (owner, 11/11/2026). With the front camera beside the
/// screen (an iPad whose camera is on the long edge, upright: `SelfieScreenMetrics.lensSide`), the line goes to the lens's height and the
/// window to the lens's side, at most `PrompterSettings.sideLensMaximumWidth` wide (owner, 23/11/2026).
nonisolated struct ReadingLayout: Equatable, Sendable {
    /// Recommended distance from the front camera to the line: just under the lens, so the eyes
    /// stay close to the viewer. The rear camera reads at the same place, so the window stays under the top bar.
    static let recommendedFrontOffset: CGFloat = 118
    /// The line sits this far down the window, as a fraction of its height…
    static let leadFraction: CGFloat = 0.25
    /// Where Cue places the line, the window starts under the top bar and the line sits at most this far down it.
    static let recommendedLeadLimit: CGFloat = 0.5
    /// …but never closer to the window's top than this.
    static let minimumLead: CGFloat = 18
    /// Room kept under a line dragged low, for the next sentences.
    static let minimumBelow: CGFloat = 88
    /// Space between the top bar's buttons and the window.
    static let topBarGap: CGFloat = 8
    /// One tap on ↑ or ↓ in Display.
    static let nudge: CGFloat = 8
    /// While a take records the box shrinks: 10 pt in on each side and 16% shorter, from the bottom (its top and the line stay put).
    static let recordingInset: CGFloat = 10
    static let recordingHeightFactor: CGFloat = 0.84
    /// Room between the text window and a card above the toolbar (`SelfieScreenMetrics.cardTop`).
    static let cardGap: CGFloat = 8

    let lensY: CGFloat
    /// The side the lens is beside (the window stands against it); nil when it is above the screen and the window is centered.
    let lensSide: FrontCameraPlacement.Side?
    /// The window's width as a fraction of the screen, as drawn (before the recording inset): the creator's, held to this screen.
    let widthFraction: Double
    let lineY: CGFloat
    let windowRect: CGRect
    /// Where the line may go on this screen: under the top bar, above the toolbar.
    let lineRange: ClosedRange<CGFloat>
    /// The line is where Cue recommends (the creator hasn't moved it).
    let isRecommended: Bool
    let screenWidth: CGFloat

    init(
        metrics: SelfieScreenMetrics,
        lineOffset: Double?,
        windowHeight: Double,
        readingWidth: Double,
        isRecording: Bool = false
    ) {
        lensY = metrics.lensY
        lensSide = metrics.lensSide
        screenWidth = metrics.screen.width
        let topLimit = Self.clamp(metrics.topControlsBottom + Self.topBarGap, to: 0...max(0, metrics.screen.height))
        let bottomLimit = max(topLimit, min(metrics.toolbarTop, metrics.cardTop ?? metrics.toolbarTop, metrics.screen.height))
        let availableHeight = bottomLimit - topLimit
        // Short layouts keep the window visible instead of inventing space below the screen.
        let minimumLead = min(Self.minimumLead, availableHeight * Self.leadFraction)
        let minimumBelow = min(Self.minimumBelow, availableHeight - minimumLead)
        // In a short layout (a tall card over the toolbar, at the largest text sizes) the two ends meet, and rounding can leave the lower
        // one a hair above the higher one: a range the wrong way round stopped the app (Arabic at the largest size on a Pro Max, 19/12/2026).
        let highestLine = topLimit + minimumLead
        lineRange = highestLine...max(highestLine, bottomLimit - minimumBelow)

        isRecommended = lineOffset == nil
        // Beside the screen the lens is at the line's own height; above it, the line sits just under it.
        let recommendedOffset = metrics.lensSide == nil ? Self.recommendedFrontOffset : 0
        let requestedLine = metrics.lensY + CGFloat(lineOffset ?? Double(recommendedOffset))
        lineY = Self.clamp(requestedLine.rounded(), to: lineRange)

        let chosenHeight = min(availableHeight, CGFloat(Self.clamp(windowHeight, to: PrompterSettings.textWindowHeightRange)))
        // Where Cue places the line, the window hugs the top bar (the line may sit deeper than a quarter, up to half); a line the creator
        // moved keeps a quarter of the window above it, and the window follows it.
        let leadLimit = chosenHeight * (isRecommended ? Self.recommendedLeadLimit : Self.leadFraction)
        let lead = max(minimumLead, min(leadLimit, lineY - topLimit))
        let top = lineY - lead
        // Recording puts the focus on the words: the box is a little narrower and 16% shorter (v29 · 5.2), from the bottom.
        let height = isRecording ? (chosenHeight * Self.recordingHeightFactor).rounded() : chosenHeight
        let span = metrics.screen.width
        let widthFraction = Self.widthFraction(readingWidth, screenWidth: span, lensSide: metrics.lensSide)
        self.widthFraction = widthFraction
        let fullWidth = (span * widthFraction).rounded()
        let inset = isRecording ? Self.recordingInset : 0
        let width = max(0, fullWidth - inset * 2)
        // Beside the lens the window keeps the widest window's gap to that edge; the recording's narrower box moves in from it.
        let sideGap = (span * (1 - PrompterSettings.widestReadingWidth) / 2).rounded()
        let x: CGFloat = switch metrics.lensSide {
        case nil: ((span - width) / 2).rounded()
        case .right?: span - sideGap - fullWidth + inset
        case .left?: sideGap + inset
        }
        windowRect = CGRect(x: x, y: top, width: width, height: min(height, bottomLimit - top))
    }

    /// The window's width as a fraction of a screen `screenWidth` wide: the creator's, within what the screen allows
    /// (`PrompterSettings.readingWidthRange(screenWidth:)`), and no wider than `PrompterSettings.sideLensMaximumWidth` beside a lens.
    static func widthFraction(_ readingWidth: Double, screenWidth: CGFloat, lensSide: FrontCameraPlacement.Side?) -> Double {
        let range = widthRange(screenWidth: screenWidth, lensSide: lensSide)
        return clamp(readingWidth, to: range)
    }

    /// The widths the window can take on this screen, beside a lens or not.
    static func widthRange(screenWidth: CGFloat, lensSide: FrontCameraPlacement.Side?) -> ClosedRange<Double> {
        let range = PrompterSettings.readingWidthRange(screenWidth: Double(screenWidth))
        guard lensSide != nil else { return range }
        return range.lowerBound...min(range.upperBound, max(range.lowerBound, PrompterSettings.sideLensMaximumWidth))
    }

    /// The practice run's layout (1.6): a box 12 pt in from the sides and 100 pt from the top, with the line 128 pt down it. The box is 310 pt
    /// tall (the board's 238 and 30% more below the line, the owner's call), less on a short screen so the card and the buttons still fit
    /// under it, never less than the board's. It does not follow the creator's own box and line: the practice is the same for everyone, and
    /// nothing of it is kept.
    init(practiceScreen screen: CGSize) {
        let height = min(max(screen.height - 542, 238), 310)
        let box = CGRect(x: 12, y: 100, width: max(0, screen.width - 24), height: height)
        lensY = 0
        lensSide = nil
        widthFraction = screen.width > 0 ? Double(box.width / screen.width) : 0
        screenWidth = screen.width
        windowRect = box
        lineY = box.minY + 128
        lineRange = lineY...lineY
        isRecommended = true
    }

    /// Where the line sits inside the window, from its top: where the current line of text goes.
    var lead: CGFloat { lineY - windowRect.minY }

    /// The line's distance below the lens, as stored in the settings.
    var lineOffset: CGFloat { lineY - lensY }

    /// A line position on this screen, as the distance to store.
    func offset(forLineAt y: CGFloat) -> Double {
        Double(Self.clamp(y, to: lineRange).rounded() - lensY)
    }

    /// The line spans the window and a little more on each side, so it reads as a guide across the text.
    var lineSpan: ClosedRange<CGFloat> {
        let leading = Self.lineInset(textLeading: windowRect.minX)
        // A centered window: the same room at both ends. Beside a lens, each end from its own side.
        let trailing = lensSide == nil ? screenWidth - leading : screenWidth - Self.lineInset(textLeading: screenWidth - windowRect.maxX)
        return leading...max(leading, trailing)
    }

    /// How far the reading line stays from the screen's edge: 16 pt past where the text starts, and never closer than 8 pt. Selfie's line
    /// and Studio's follow this one rule, so they have the same room at their ends.
    static func lineInset(textLeading: CGFloat) -> CGFloat {
        max(8, textLeading - 16)
    }

    private static func clamp<Value: Comparable>(_ value: Value, to range: ClosedRange<Value>) -> Value {
        min(range.upperBound, max(range.lowerBound, value))
    }
}
