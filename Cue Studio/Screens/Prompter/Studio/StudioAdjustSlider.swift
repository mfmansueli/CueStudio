//
//  StudioAdjustSlider.swift
//  Cue Studio
//

import SwiftUI

/// The slider of the quick adjustment chosen in Studio's bar (`StudioAdjustBar`): Size, Line or Margin, the system's slider with its name and
/// value above it. It takes the place of the speed slider while an adjustment is chosen (`StudioControlPanel`), so choosing one changes nothing
/// of the bar's size. On a regular-width screen (an iPad, often behind a teleprompter's glass) the text grows to 80 points and the margins
/// to 30% of the width a side, so the column can be as narrow as the eyes want; elsewhere 12–56 and 8–40, the defaults unchanged.
struct StudioAdjustSlider: View {
    let adjustment: StudioAdjustment
    /// The width the text has, for how wide the margins may get.
    var screenWidth: CGFloat = 0

    @Environment(SessionSetupService.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isRegularWidth: Bool { sizeClass == .regular }

    var body: some View {
        switch adjustment {
        case .size: sizeSlider
        case .line: lineSlider
        case .margin: marginSlider
        }
    }

    /// The text size in Selfie points, 12 to 56 in whole points (80 on a regular-width screen), written as Settings › Prompter writes it
    /// (Studio draws it 1.35× bigger).
    private var sizeSlider: some View {
        let spec = CueSliderSpec.textSize(regularWidth: isRegularWidth)
        return LabeledSlider(
            label: String(localized: "Size"), valueText: String(localized: "\(Int(session.prompter.size.rounded())) pt"),
            value: Binding(
                get: { session.prompter.size },
                set: { session.prompter.size = min(spec.range.upperBound, max(spec.range.lowerBound, $0.rounded())) }
            ),
            range: spec.range, step: spec.step,
            accessibilityIdentifier: "studio.slider.size"
        )
    }

    /// Where the reading line crosses the screen, from the top: 10% to 60%.
    private var lineSlider: some View {
        let range = PrompterSettings.guideRange
        return LabeledSlider(
            label: StudioAdjustment.line.title,
            valueText: (session.prompter.guidePosition).formatted(.percent.precision(.fractionLength(0)).locale(.interface)),
            value: Binding(
                get: { (session.prompter.guidePosition * 100).rounded() },
                set: { session.prompter.guidePosition = min(range.upperBound, max(range.lowerBound, $0 / 100)) }
            ),
            range: (range.lowerBound * 100)...(range.upperBound * 100), step: 1,
            accessibilityIdentifier: "studio.slider.line"
        )
    }

    private var marginSlider: some View {
        let spec = CueSliderSpec.margins(screenWidth: Double(screenWidth), regularWidth: isRegularWidth)
        let range = spec.range
        return LabeledSlider(
            label: String(localized: "Margin"), valueText: String(localized: "\(Int(session.prompter.margin)) pt"),
            valueSamples: [String(localized: "\(Int(range.upperBound)) pt")],
            value: Binding(
                get: { min(range.upperBound, session.prompter.margin) },
                set: { session.prompter.margin = min(range.upperBound, max(range.lowerBound, $0)) }
            ),
            range: spec.range, step: spec.step,
            accessibilityIdentifier: "studio.slider.margin"
        )
    }
}
