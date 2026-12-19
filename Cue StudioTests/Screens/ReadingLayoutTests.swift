//
//  ReadingLayoutTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

/// The reading line under the lens, and the text window that follows it.
@Suite("ReadingLayout")
struct ReadingLayoutTests {
    /// iPhone 17: Dynamic Island inset 62, top bar ends at 106, toolbar starts at 628.
    private let iPhone17 = SelfieScreenMetrics()
    /// iPhone SE: status bar inset 20, a shorter screen.
    private let iPhoneSE = SelfieScreenMetrics(screen: CGSize(width: 375, height: 667), topInset: 20, topBarBottom: 64, toolbarTop: 440)
    /// Under the iPhone 17 top bar (106 + 8) and above its toolbar.
    private let windowTopLimit: CGFloat = 114
    private let highestLine: CGFloat = 132
    private let lowestLine: CGFloat = 540
    /// iPhone 16 Pro Max.
    private let proMax = SelfieScreenMetrics(screen: CGSize(width: 440, height: 956), topInset: 62, topBarBottom: 106, toolbarTop: 710)

    /// iPhone 15 Pro as measured: the bar (59 to 113) is taller than its buttons, whose glass ends at 81 + 22 = 103.
    private let measuredBar = SelfieScreenMetrics(
        screen: CGSize(width: 393, height: 852), topInset: 59, topBarBottom: 113, topBarCenter: 81, toolbarTop: 640
    )

    private func layout(
        _ metrics: SelfieScreenMetrics? = nil,
        offset: Double? = nil,
        height: Double = 250,
        width: Double = 0.6,
        recording: Bool = false
    ) -> ReadingLayout {
        ReadingLayout(
            metrics: metrics ?? iPhone17, lineOffset: offset, windowHeight: height, readingWidth: width, isRecording: recording
        )
    }

    /// The recommendation card over the toolbar before the take: on an iPhone SE the text window ends above it instead of under it, and
    /// takes its full height back once the card goes.
    @Test func theWindowEndsAboveTheRecommendationCardOnAShortScreen() {
        var withCard = iPhoneSE
        withCard.cardTop = 300
        let tall = layout(iPhoneSE, height: 360)
        #expect(tall.windowRect.maxY > 300, "without the card the window reaches lower")
        let fitted = layout(withCard, height: 360)
        #expect(fitted.windowRect.maxY <= 300)
        #expect(fitted.windowRect.height > 0)
        #expect(layout(height: 250).windowRect == layout({ var m = iPhone17; m.cardTop = 620; return m }(), height: 250).windowRect,
                "on a tall screen a card under the window changes nothing")
    }

    /// A card that leaves the line less than `minimumLead + minimumBelow` of room: the line's range meets itself, and must never come out
    /// the wrong way round by a rounding (top bar 105.6398, card 173.9768 left the lower end 1e-14 above the higher one, and the app stopped).
    @Test func aCardThatLeavesLittleRoomNeverTurnsTheLineRangeAround() {
        var tight = SelfieScreenMetrics(screen: CGSize(width: 440, height: 956), topInset: 62, topBarBottom: 105.6398, toolbarTop: 710)
        tight.cardTop = 173.9768
        let measured = layout(tight)
        #expect(measured.lineRange.lowerBound <= measured.lineRange.upperBound)
        #expect(measured.lineRange.contains(measured.lineY))
        // The same over many measured-looking positions of the bar and the card.
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        for _ in 0..<5_000 {
            var metrics = tight
            metrics.topBarBottom = (100 + next() * 15 * 10_000).rounded() / 10_000
            metrics.cardTop = (120 + next() * 100 * 10_000).rounded() / 10_000
            let layout = layout(metrics, height: 120 + next() * 300)
            #expect(layout.lineRange.lowerBound <= layout.lineRange.upperBound)
            #expect(layout.windowRect.height >= 0)
        }
    }

    // MARK: - Line

    @Test func frontCameraLineSitsJustUnderTheLens() {
        let layout = layout()
        #expect(layout.lensY == 31)
        #expect(layout.lineY == 149)
        #expect(layout.lineOffset == 118)
        #expect(layout.isRecommended)
    }

    /// Owner, 11/11/2026: the window sits right under the top bar's buttons with either camera, every window height, before and while
    /// recording, on every iPhone, while Cue places the line (the layout no longer asks which camera is on).
    @Test func cuesPlaceHugsTheTopBarsButtonsAtEveryHeight() {
        for metrics in [iPhone17, iPhoneSE, proMax, measuredBar] {
            for height in [160.0, 200, 250, 300, 380] {
                for recording in [false, true] {
                    let result = layout(metrics, height: height, recording: recording)
                    #expect(result.windowRect.minY == metrics.topControlsBottom + ReadingLayout.topBarGap, "\(metrics.screen) \(height) \(recording)")
                    #expect(result.lineY == min(result.lineRange.upperBound, max(result.lineRange.lowerBound, (metrics.lensY + 118).rounded())))
                    #expect(result.windowRect.contains(CGPoint(x: result.windowRect.midX, y: result.lineY)))
                }
            }
        }
    }

    /// The bar is taller than its buttons: the window starts 8 pt under the buttons' glass, not under the bar.
    @Test func theWindowStartsUnderTheButtonsNotUnderTheBar() {
        #expect(measuredBar.topControlsBottom == 103)
        #expect(layout(measuredBar).windowRect.minY == 111)
        var unmeasured = measuredBar
        unmeasured.topBarCenter = nil
        #expect(layout(unmeasured).windowRect.minY == 121, "until the buttons are measured, under the bar")
    }

    /// Recording shortens the window from the bottom: its top and the line stay where the creator was reading.
    @Test func recordingKeepsTheWindowsTopAndLine() {
        for offset in [Double?.none, 200, 320] {
            let idle = layout(offset: offset, height: 300)
            let recording = layout(offset: offset, height: 300, recording: true)
            #expect(recording.windowRect.minY == idle.windowRect.minY)
            #expect(recording.lineY == idle.lineY)
            #expect(recording.windowRect.height == (300 * ReadingLayout.recordingHeightFactor).rounded())
        }
    }

    @Test func aMovedLineKeepsItsDistanceFromTheLensOnEveryIPhone() {
        for metrics in [iPhone17, iPhoneSE, proMax] {
            let layout = layout(metrics, offset: 150)
            #expect(layout.lineY - layout.lensY == 150)
            #expect(!layout.isRecommended)
        }
    }

    @Test func theLineStaysBetweenTheTopBarAndTheToolbar() {
        #expect(layout(offset: -200).lineY == highestLine)
        #expect(layout(offset: 2000).lineY == lowestLine)
    }

    @Test func storedOffsetsAreClampedToWhatFits() {
        let layout = layout()
        #expect(layout.offset(forLineAt: 10) == Double(highestLine - 31))
        #expect(layout.offset(forLineAt: 200) == 169)
    }

    // MARK: - Window

    @Test func theLineSitsAQuarterDownTheWindowWhenThereIsRoom() {
        let layout = layout(offset: 250)
        #expect(layout.lead == 62.5)
        #expect(layout.windowRect.minY < layout.lineY && layout.lineY < layout.windowRect.maxY)
    }

    @Test func theWindowNeverGoesAboveTheTopBar() {
        // Just under the lens there is no room for a quarter: the window starts under the top bar.
        let layout = layout()
        #expect(layout.windowRect.minY == windowTopLimit)
        #expect(layout.lead >= ReadingLayout.minimumLead)
    }

    @Test func theWindowFollowsTheLine() {
        let upper = layout(offset: 200)
        let lower = layout(offset: 240)
        #expect(lower.windowRect.minY - upper.windowRect.minY == 40)
        #expect(lower.windowRect.height == upper.windowRect.height)
    }

    @Test func theWindowNeverRunsIntoTheToolbar() {
        let layout = layout(offset: 480, height: 380)
        #expect(layout.windowRect.maxY <= 628)
        #expect(layout.windowRect.contains(CGPoint(x: layout.windowRect.midX, y: layout.lineY)))
    }

    @Test func windowSizeStaysInRange() {
        #expect(layout(offset: 250, height: 1000).windowRect.height == 380)
        #expect(layout(offset: 250, height: 20).windowRect.height == 160)
        #expect(layout(width: 0.99).windowRect.width == (402 * 0.93).rounded())
        #expect(layout(width: 0.2).windowRect.width == (402 * 0.5).rounded())
    }

    @Test func theWindowIsCentered() {
        let window = layout().windowRect
        #expect(abs(window.midX - 201) <= 0.5)
    }

    @Test func theLineReachesALittlePastTheWindow() {
        let layout = layout()
        #expect(layout.lineSpan.lowerBound == layout.windowRect.minX - 16)
        #expect(layout.lineSpan.upperBound == 402 - layout.lineSpan.lowerBound)
    }

    @Test func savedWindowAndOffsetsFitPhonesAndIPadOrientations() {
        let portraitPad = SelfieScreenMetrics(
            screen: CGSize(width: 834, height: 1194), topInset: 24, topBarBottom: 68, toolbarTop: 960
        )
        let landscapePad = SelfieScreenMetrics(
            screen: CGSize(width: 1194, height: 834), topInset: 24, topBarBottom: 68, toolbarTop: 600
        )
        let shortLayout = SelfieScreenMetrics(
            screen: CGSize(width: 667, height: 375), topInset: 20, topBarBottom: 64, toolbarTop: 130
        )
        for metrics in [iPhone17, iPhoneSE, proMax, measuredBar, portraitPad, landscapePad, shortLayout] {
            for offset in [Double?.none, -200, 320, 2000] {
                let result = layout(metrics, offset: offset, height: 380, width: 0.93)
                #expect(result.windowRect.minX >= 0)
                #expect(result.windowRect.maxX <= metrics.screen.width)
                #expect(result.windowRect.minY >= metrics.topControlsBottom)
                #expect(result.windowRect.maxY <= min(metrics.toolbarTop, metrics.screen.height))
                #expect(result.lineY >= result.windowRect.minY)
                #expect(result.lineY <= result.windowRect.maxY)
            }
        }
    }

    // MARK: - iPad

    /// iPad Pro 13", upright, top bar to 80, toolbar from 1200.
    private func pad13(lensSide: FrontCameraPlacement.Side? = nil) -> SelfieScreenMetrics {
        var metrics = SelfieScreenMetrics(screen: CGSize(width: 1032, height: 1376), topInset: 24, topBarBottom: 80, toolbarTop: 1200)
        metrics.lensSide = lensSide
        return metrics
    }

    /// Owner, 23/11/2026: with the lens beside the screen the line goes to the lens's height and the window, at most 60% wide, to its
    /// side, with the default window's gap to the edge.
    @Test func besideTheLensTheWindowStandsAgainstItsSide() {
        let right = layout(pad13(lensSide: .right), width: 0.93)
        #expect(right.lensY == 688)
        #expect(right.lineY == 688)
        #expect(right.widthFraction == PrompterSettings.sideLensMaximumWidth)
        #expect(right.windowRect.width == 619)
        #expect(right.windowRect.maxX == 996, "36 pt from the right edge")
        let left = layout(pad13(lensSide: .left), width: 0.93)
        #expect(left.windowRect.minX == 36)
        #expect(left.windowRect.width == 619)
        // The recording's narrower box keeps its distance from the lens's side.
        let recording = layout(pad13(lensSide: .right), width: 0.93, recording: true)
        #expect(recording.windowRect.maxX == 996 - ReadingLayout.recordingInset)
        // The line reaches past the text at both ends, each from its own side.
        #expect(right.lineSpan.lowerBound == ReadingLayout.lineInset(textLeading: right.windowRect.minX))
        #expect(right.lineSpan.upperBound == 1032 - ReadingLayout.lineInset(textLeading: 36))
    }

    @Test func aMovedLineStillMovesBesideTheLens() {
        let moved = layout(pad13(lensSide: .right), offset: -200)
        #expect(moved.lineY == 488)
        #expect(!moved.isRecommended)
    }

    /// CAM-8: on a wide screen the window may be as narrow as 360 pt (about an iPhone's width); an iPhone keeps 50%.
    @Test func aWideScreenAllowsANarrowerWindowInPoints() {
        let narrow = layout(pad13(), width: 0.2)
        #expect(narrow.windowRect.width == 360)
        #expect(abs(narrow.windowRect.midX - 516) <= 1)
        #expect(layout(width: 0.2).windowRect.width == (402 * 0.5).rounded())
    }

    /// Without a lens beside the screen (every iPhone, an iPad in landscape) nothing moves.
    @Test func noLensSideKeepsTheCenteredWindow() {
        let centered = layout(pad13(), width: 0.93)
        #expect(centered.lensSide == nil)
        #expect(abs(centered.windowRect.midX - 516) <= 1)
        #expect(centered.lineY == 130, "118 pt under the lens")
    }
}
