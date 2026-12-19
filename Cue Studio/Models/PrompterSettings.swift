//
//  PrompterSettings.swift
//  Cue Studio
//

import Foundation

/// How the prompter looks and scrolls. Shared by Selfie and Studio mode.
nonisolated struct PrompterSettings: Codable, Hashable, Sendable {
    /// The speeds of the slider's ends, 0.2× and 2× (`SpeedScale`): 30 to 300 words a minute, 0.14 to 1.4 of the stored scale. Taken from the
    /// scale so the range and the stops never disagree.
    static let speedRange: ClosedRange<Double> = SpeedScale.slowestSpeed...SpeedScale.fastestSpeed
    /// Selfie text in points, 12 (a long script in a small window) to 56; Studio reads it 1.35× bigger.
    static let sizeRange: ClosedRange<Double> = 12...56
    static let lineSpacingRange: ClosedRange<Double> = 1...2
    static let marginRange: ClosedRange<Double> = 8...40
    static let backgroundOpacityRange: ClosedRange<Double> = 0...1
    static let cameraBlurRange: ClosedRange<Double> = 0...20
    static let guideRange: ClosedRange<Double> = 0.1...0.7
    static let readingWidthRange: ClosedRange<Double> = 0.5...0.93
    /// The narrowest Selfie window in points: about 7 cm on an iPad (132 pt an inch), close to an iPhone's whole width, so the eyes
    /// sweep as little as they do on a phone. On a screen wider than 720 pt the window can go below half the screen down to it.
    static let minimumReadingWidthPoints: Double = 360
    /// Beside a lens on the side (an iPad whose camera is on the long edge, upright: `FrontCameraPlacement`), the window is at most
    /// this much of the screen, against that side, so the words stay near the lens.
    static let sideLensMaximumWidth: Double = 0.6
    /// Studio's biggest text on a regular-width screen (an iPad): read from further away, behind glass, on a bigger screen.
    static let regularWidthMaximumSize: Double = 80
    /// Studio's margins may take up to this much of the screen's width on each side on a regular-width screen (40 pt elsewhere).
    static let regularWidthMarginFraction: Double = 0.3
    static let textWindowHeightRange: ClosedRange<Double> = 160...380
    /// The text window an iPhone opens with the first time (the owner, 17/12/2026): 68% of the screen's width, 290 points tall. New sessions
    /// keep the saved dimensions, and layout clamps them to the space on the current device. A regular-width screen opens with its own
    /// (`firstUse(regularWidth:)`).
    static let defaultReadingWidth: Double = 0.68
    static let defaultTextWindowHeight: Double = 290
    /// The widest window: the one a lens beside the screen keeps its gap from (`ReadingLayout`), and a width the drag settles on.
    static var widestReadingWidth: Double { readingWidthRange.upperBound }
    /// The reading line an iPhone opens with the first time: 10% down the screen (the owner, 17/12/2026), the Reading line slider's "Near
    /// camera" end. Stored as a dragged line is, in points below the lens: 10% of the design iPhone (874 points tall, the lens 31 down) is 56,
    /// which reads 10% on every iPhone; the layout holds the line just under the top bar's buttons.
    static let firstUseReadingLineOffset: Double = 56
    /// An iPad's first window: 52% of the screen, 434 points on an 11-inch iPad (834). With `marginRange`'s 40-point margins it leaves
    /// 354 points of text at 30 points, the 23 characters a line the iPhone's 68% window reads at 22 (`firstUse(regularWidth:)`).
    static let regularWidthReadingWidth: Double = 0.52
    /// Studio mode is read from further away, so its text is bigger than the selfie panel's.
    static let studioScale: Double = 1.35

    /// The Selfie window's widths on a screen `screenWidth` points wide: 50% to 93%, and on a wide screen down to
    /// `minimumReadingWidthPoints`. An iPhone keeps 50% to 93%.
    static func readingWidthRange(screenWidth: Double) -> ClosedRange<Double> {
        guard screenWidth > 0 else { return readingWidthRange }
        return min(readingWidthRange.lowerBound, minimumReadingWidthPoints / screenWidth)...readingWidthRange.upperBound
    }

    /// Text sizes: 12 to 56 points, up to `regularWidthMaximumSize` on a regular-width screen.
    static func sizeRange(regularWidth: Bool) -> ClosedRange<Double> {
        regularWidth ? sizeRange.lowerBound...regularWidthMaximumSize : sizeRange
    }

    /// Studio's margins on a screen `screenWidth` points wide: 8 to 40 points, and on a regular-width screen up to
    /// `regularWidthMarginFraction` of the width (in whole steps of 2 points).
    static func marginRange(screenWidth: Double, regularWidth: Bool) -> ClosedRange<Double> {
        guard regularWidth else { return marginRange }
        let wide = (screenWidth * regularWidthMarginFraction / 2).rounded(.down) * 2
        return marginRange.lowerBound...max(marginRange.upperBound, wide)
    }

    /// What a saved size or margin is held to when read back: anything a screen could have set.
    private static let storedSizeRange: ClosedRange<Double> = sizeRange.lowerBound...regularWidthMaximumSize
    private static let storedMarginRange: ClosedRange<Double> = marginRange.lowerBound...600

    /// These settings as the Selfie window draws them: Studio's bigger sizes and margins on an iPad are held to 56 and 40 points there,
    /// so a column narrowed for a teleprompter's glass never empties the window.
    var heldToSelfie: PrompterSettings {
        var settings = self
        settings.size = min(size, Self.sizeRange.upperBound)
        settings.margin = min(margin, Self.marginRange.upperBound)
        return settings
    }

    /// Stored as a multiple of `ReadTime.wordsPerMinuteAtOneX` (215 words a minute at 1.0); the default, a natural 150 words a minute (0.698
    /// stored), reads 1× (`SpeedScale`).
    var speed: Double = ReadTime.naturalSpeed
    var font: PrompterFont = .lexend
    var size: Double = 22
    var lineSpacing: Double = 1
    var alignment: LineAlignment = .center
    var textColor: PrompterTextColor = .white
    var margin: Double = 8
    /// Selfie text window width as a fraction of the screen, 50% to 93% (narrower on a wide screen:
    /// `readingWidthRange(screenWidth:)`). Narrowing it keeps the eyes stiller. The same fraction fits other screen sizes.
    var readingWidth: Double = PrompterSettings.defaultReadingWidth
    /// Selfie text window height in points.
    var textWindowHeight: Double = PrompterSettings.defaultTextWindowHeight
    /// Where the Selfie reading line sits, as its distance below the front camera in points. Nil
    /// keeps the recommended spot (just under the lens, or 36% down the frame with the rear camera).
    /// Kept as a distance from the lens so the line lands in the same place on any iPhone.
    var readingLineOffset: Double?
    /// How dark the Selfie panel is behind the text. Preview only, never recorded.
    /// 43%, not the 40% first asked for: the least shade under which white text reads 3:1 over a white wall (3.14:1; 40% gave 2.85:1;
    /// the owner, 17/12/2026; `PrompterSettingsTests.whiteTextReadsOverAWhiteWall`).
    var backgroundOpacity: Double = 0.43
    /// Blur of the camera behind the Selfie panel, 0 (off) to 20 (see `CameraBlurLevel`). Preview
    /// only, never recorded.
    var cameraBlur: Double = 0
    var showsGuide: Bool = true
    /// Studio reading line position, as a fraction of the text area height.
    var guidePosition: Double = 0.1
    var isMirrored: Bool = false
    /// Turns the text upside down, for rigs that reflect it from below (Settings › Prompter › Rigs).
    var isFlippedVertically: Bool = false
    /// "custom" when the Selfie camera shows the creator's own safe zone (Aa › Window); nil follows the network the video is recorded
    /// for. A network's raw value saved by older builds reads as nil (`SafeZoneChoice.pick(fromKey:)`).
    var safeZoneKey: String?
    /// Voice Following unless the creator picked Steady (the owner, 30/10/2026: it is what Cue is for). A session that can't follow the voice
    /// (no microphone, a language this iPhone can't recognize) reads Steady for itself and keeps this as it is (`PrompterViewModel`).
    var scrollMode: ScrollMode = .voice
    /// Which rule saved `scrollMode`. Settings saved before Voice Following became everyone's default (no revision) open on Voice Following
    /// once, even if they said Steady (the owner, 31/10/2026); written again, they carry today's revision, so a Steady picked from now on stays.
    private(set) var scrollModeRevision: Int = PrompterSettings.voiceForEveryoneRevision
    var studioBackground: StudioBackground = .black
    /// Cues: performance cues like PAUSE or SMILE in the prompter (the switch "Cues", in Settings › Prompter › Reading and Aa › Reading).
    /// On unless the creator turned it off (the owner, 16/12/2026: a script marked with cues is marked to be read with them).
    var showsCues: Bool = true
    /// Which rule saved `showsCues`, as `scrollModeRevision` does: settings saved while the cues were off from the start open with it on
    /// once, and an off picked from now on stays.
    private(set) var cuesRevision: Int = PrompterSettings.cuesForEveryoneRevision
    /// "Custom" safe zone margins.
    var customSafeZone = SafeZoneMargins()
    // MARK: - The text box and the reading line (v29 · L8)

    /// The recorder's text box, as the v29 handle (⌟) resizes it. The box is the Selfie text window: these are the
    /// same stored values as `readingWidth` and `textWindowHeight`, so nothing is saved twice and settings saved by v27
    /// open at today's size. The width is a fraction of the screen (0.5–0.93), not points, so one value fits every iPhone.
    var boxWidth: Double {
        get { readingWidth }
        set { readingWidth = min(Self.readingWidthRange.upperBound, max(Self.readingWidthRange.lowerBound, newValue)) }
    }

    /// The box's height in points (160–380).
    var boxHeight: Double {
        get { textWindowHeight }
        set { textWindowHeight = min(Self.textWindowHeightRange.upperBound, max(Self.textWindowHeightRange.lowerBound, newValue)) }
    }

    /// The reading line as a fraction of the screen's height, 0.10 (by the camera) to 0.50 (the middle). Stored, like
    /// before, as points below the lens (`readingLineOffset`), so it follows the screen it is read on; nil keeps the
    /// recommended spot (0.22 of a typical iPhone).
    static let readingLineRange: ClosedRange<Double> = 0.10...0.50
    static let defaultReadingLine: Double = 0.22

    func readingLine(on screen: ReadingLinePercent) -> Double {
        screen.percent(for: ReadingLinePlacement(offset: readingLineOffset)) / 100
    }

    mutating func setReadingLine(_ fraction: Double, on screen: ReadingLinePercent) {
        let clamped = min(Self.readingLineRange.upperBound, max(Self.readingLineRange.lowerBound, fraction))
        readingLineOffset = screen.placement(forPercent: clamped * 100).offset
    }

    /// Words a minute that 1.0× meant when `speed` was saved. Builds before v7 read 150 at 1.0×;
    /// a saved speed is converted on load so the creator keeps the pace they chose.
    private(set) var speedCalibration: Double = ReadTime.wordsPerMinuteAtOneX

    init() {}

    // MARK: - First use

    /// What the prompter opens with the first time, and after Reset my setup. An iPhone: 22-point text, lines 1.00 apart, a window 68% wide
    /// and 290 points tall with 8-point margins, the line 10% down the screen, a 43% shade and no blur (the owner, 17/12/2026); Studio reads
    /// the same text `studioScale` bigger (30 points) with its line 10% down. A regular-width screen (an iPad) scales the iPhone's look by
    /// `studioScale`, as Studio does for a screen read from further away: 30-point text (41 in Studio), a window as tall as it goes (290 ×
    /// 1.35 is past the 380 of `textWindowHeightRange`: 12.7 lines, the iPhone's 13.2) and 52% wide with 40-point margins
    /// (`regularWidthReadingWidth`), and the line where Cue puts it under (or beside) the lens.
    static func firstUse(regularWidth: Bool) -> PrompterSettings {
        var settings = PrompterSettings()
        settings.resetWindow(regularWidth: regularWidth)
        settings.readingLineOffset = regularWidth ? nil : firstUseReadingLineOffset
        guard regularWidth else { return settings }
        settings.size = (settings.size * studioScale).rounded()
        return settings
    }

    /// The text window's first size and margins on an iPhone (`regularWidth` false) or an iPad.
    mutating func resetWindow(regularWidth: Bool) {
        readingWidth = regularWidth ? Self.regularWidthReadingWidth : Self.defaultReadingWidth
        textWindowHeight = regularWidth
            ? min(Self.textWindowHeightRange.upperBound, (Self.defaultTextWindowHeight * Self.studioScale).rounded())
            : Self.defaultTextWindowHeight
        margin = regularWidth ? Self.marginRange.upperBound : PrompterSettings().margin
    }

    /// "1×": how many times the natural reading pace (`SpeedScale`).
    var speedLabel: String {
        SpeedScale.label(forSpeed: speed)
    }

    /// A speed on the slider: on a step of 5 words a minute, within the range.
    static func clampedSpeed(_ value: Double) -> Double {
        let snapped = (value * ReadTime.wordsPerMinuteAtOneX / wordsPerMinuteStep).rounded() * wordsPerMinuteStep / ReadTime.wordsPerMinuteAtOneX
        return min(speedRange.upperBound, max(speedRange.lowerBound, snapped))
    }

    /// The speed slider moves in steps of this many words a minute.
    static let wordsPerMinuteStep: Double = 5

    /// The same reading pace, expressed on the current stored scale: 1.0 saved at 150 words a minute
    /// becomes 0.698 at 215. A speed past today's range (the 3×, 4× and 5× the slider had before 20/10/2026) opens on the nearest end, 2×.
    static func recalibrated(_ speed: Double, savedAt wordsPerMinute: Double) -> Double {
        // Saved on the current scale: kept exactly as it was (only held to the range).
        guard wordsPerMinute != ReadTime.wordsPerMinuteAtOneX else {
            return min(speedRange.upperBound, max(speedRange.lowerBound, speed))
        }
        return clampedSpeed(speed * wordsPerMinute / ReadTime.wordsPerMinuteAtOneX)
    }

    /// "Off", "Subtle", "Soft", "Medium".
    var cameraBlurLabel: String { CameraBlurLevel(amount: cameraBlur).label }

    // MARK: - Coding

    /// What 1.0× read before the calibration was saved with the settings.
    private static let legacyWordsPerMinute: Double = 150

    /// The `scrollModeRevision` from which a saved Steady is the creator's choice.
    static let voiceForEveryoneRevision = 1

    /// The `cuesRevision` from which a saved Cues off is the creator's choice.
    static let cuesForEveryoneRevision = 1

    /// Every field is optional so settings saved by older builds keep what they can: a new field
    /// never resets the creator's font, size or speed.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = PrompterSettings()
        let savedAt = try container.decodeIfPresent(Double.self, forKey: .speedCalibration) ?? Self.legacyWordsPerMinute
        speed = try container.decodeIfPresent(Double.self, forKey: .speed).map { Self.recalibrated($0, savedAt: savedAt) } ?? defaults.speed
        font = (try? container.decodeIfPresent(PrompterFont.self, forKey: .font)) ?? defaults.font
        let storedSize = try container.decodeIfPresent(Double.self, forKey: .size) ?? defaults.size
        size = min(Self.storedSizeRange.upperBound, max(Self.storedSizeRange.lowerBound, storedSize))
        lineSpacing = try container.decodeIfPresent(Double.self, forKey: .lineSpacing) ?? defaults.lineSpacing
        alignment = (try? container.decodeIfPresent(LineAlignment.self, forKey: .alignment)) ?? defaults.alignment
        textColor = (try? container.decodeIfPresent(PrompterTextColor.self, forKey: .textColor)) ?? defaults.textColor
        let storedMargin = try container.decodeIfPresent(Double.self, forKey: .margin) ?? defaults.margin
        margin = min(Self.storedMarginRange.upperBound, max(Self.storedMarginRange.lowerBound, storedMargin))
        readingWidth = try container.decodeIfPresent(Double.self, forKey: .readingWidth) ?? defaults.readingWidth
        textWindowHeight = try container.decodeIfPresent(Double.self, forKey: .textWindowHeight) ?? defaults.textWindowHeight
        readingLineOffset = try container.decodeIfPresent(Double.self, forKey: .readingLineOffset)
        backgroundOpacity = try container.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? defaults.backgroundOpacity
        cameraBlur = try container.decodeIfPresent(Double.self, forKey: .cameraBlur) ?? defaults.cameraBlur
        showsGuide = try container.decodeIfPresent(Bool.self, forKey: .showsGuide) ?? defaults.showsGuide
        guidePosition = try container.decodeIfPresent(Double.self, forKey: .guidePosition) ?? defaults.guidePosition
        isMirrored = try container.decodeIfPresent(Bool.self, forKey: .isMirrored) ?? defaults.isMirrored
        isFlippedVertically = try container.decodeIfPresent(Bool.self, forKey: .isFlippedVertically) ?? defaults.isFlippedVertically
        safeZoneKey = try container.decodeIfPresent(String.self, forKey: .safeZoneKey)
        let savedMode = (try? container.decodeIfPresent(ScrollMode.self, forKey: .scrollMode)) ?? defaults.scrollMode
        let savedRevision = (try? container.decodeIfPresent(Int.self, forKey: .scrollModeRevision)) ?? 0
        scrollMode = savedRevision < Self.voiceForEveryoneRevision ? defaults.scrollMode : savedMode
        studioBackground = (try? container.decodeIfPresent(StudioBackground.self, forKey: .studioBackground)) ?? defaults.studioBackground
        let savedCues = try container.decodeIfPresent(Bool.self, forKey: .showsCues) ?? defaults.showsCues
        let savedCuesRevision = (try? container.decodeIfPresent(Int.self, forKey: .cuesRevision)) ?? 0
        showsCues = savedCuesRevision < Self.cuesForEveryoneRevision ? defaults.showsCues : savedCues
        customSafeZone = (try? container.decodeIfPresent(SafeZoneMargins.self, forKey: .customSafeZone)) ?? defaults.customSafeZone
    }
}
