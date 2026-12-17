//
//  CueSliderSpec.swift
//  Cue Studio
//

import Foundation

/// The range, step and default of each slider in the app (v29, `02-Tokens.md` §6): minimums and
/// maximums that make sense for what is being changed. One place, so a screen never invents its own
/// and a test can hold the table to the design. Values are in the units the slider shows (wpm, %, pt).
/// A choice of a few words (S/M/L/XL, Off/Light/Strong) is a segmented control, not a slider.
nonisolated struct CueSliderSpec: Equatable, Sendable {
    let range: ClosedRange<Double>
    /// Nil for a smooth control.
    let step: Double?
    let defaultValue: Double

    init(_ range: ClosedRange<Double>, step: Double? = nil, default defaultValue: Double) {
        self.range = range
        self.step = step
        self.defaultValue = defaultValue
    }

    // MARK: - Settings › Prompter and the recorder (Steady only)

    /// Words a minute: 30–300 (0.2× to 2× of `SpeedScale`), a stop every 15 (0.1×), 150 is the natural pace.
    static let speed = CueSliderSpec(30...300, step: 15, default: 150)
    /// Selfie points, 12–56 in whole points (`PrompterSettings.sizeRange`), an iPhone's first size by default.
    static let textSize = CueSliderSpec(PrompterSettings.sizeRange, step: 1, default: PrompterSettings().size)
    /// Percent of the screen's height, from the camera (10%) to the middle (50%).
    static let readingLine = CueSliderSpec(10...50, step: 1, default: 22)
    /// Points on each side of the text, an iPhone's first margins by default.
    static let margins = CueSliderSpec(PrompterSettings.marginRange, step: 2, default: PrompterSettings().margin)

    /// Selfie points on a screen of that width class: up to 80 on a regular-width one (Studio on an iPad, `PrompterSettings`).
    static func textSize(regularWidth: Bool) -> CueSliderSpec {
        guard regularWidth else { return textSize }
        return CueSliderSpec(PrompterSettings.sizeRange(regularWidth: true), step: 1, default: PrompterSettings.firstUse(regularWidth: true).size)
    }

    /// Margins on a screen `screenWidth` wide: up to 30% of it a side on a regular-width one (Studio on an iPad behind glass).
    static func margins(screenWidth: Double, regularWidth: Bool) -> CueSliderSpec {
        guard regularWidth else { return margins }
        let first = PrompterSettings.firstUse(regularWidth: true).margin
        return CueSliderSpec(PrompterSettings.marginRange(screenWidth: screenWidth, regularWidth: true), step: 2, default: first)
    }

    // MARK: - Editor

    /// Text size on the video, in points.
    static let textPoints = CueSliderSpec(24...120, step: 2, default: 64)
    /// Glow of a text, in percent.
    static let textGlow = CueSliderSpec(0...100, step: 5, default: 35)
    /// A text's turn, in degrees either way: upright by default.
    static let textTurn = CueSliderSpec(-180...180, step: 1, default: 0)
    /// A text effect's own strength (shine, depth, glow…), in percent.
    static let effectStrength = CueSliderSpec(0...100, step: 5, default: 60)
    /// Seconds a text effect's way in takes (`TextEffectKind.durationRange`).
    static let effectDuration = CueSliderSpec(TextEffectKind.durationRange, step: 0.1, default: 1)
    /// Your voice, in percent: 100% is as recorded.
    static let voice = CueSliderSpec(0...200, step: 5, default: 100)
    /// Music, in percent: it ducks under your voice.
    static let music = CueSliderSpec(0...100, step: 5, default: 20)
    /// How fast a clip plays.
    static let clipSpeed = CueSliderSpec(0.5...3, step: 0.1, default: 1)
    /// How much of a filter shows, in percent.
    static let filterIntensity = CueSliderSpec(0...100, step: 1, default: 70)
}
