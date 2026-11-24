//
//  PaletteContrastTests+ColorCues.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

extension PaletteContrastTests {
    /// The second cues beside a colour (Differentiate Without Color, DESIGN_PROJECT §65): the ⚠ of a hook that runs long on its orange chip in
    /// Script details, the ▶ of the caption line playing on its yellow card, the ✓ of a picked topic (1.2) or platform (1.3) on its tinted
    /// glass chip over the night, and the ✓ badge of the chosen Pro plan on its card. Icons that inform need 3:1; the ⚠ and the ▶ sit in a
    /// line of text, so they get 4.5:1. With and without Increase Contrast.
    @Test func theCuesBesideAColourAreSeen() {
        for contrast in [UIAccessibilityContrast.normal, .high] {
            let traits = UITraitCollection(userInterfaceStyle: .dark).modifyingTraits { $0.accessibilityContrast = contrast }
            let card = Self.layered(Palette.warnSoft, over: Self.layered(Palette.surface2, traits: traits), traits: traits)
            let hook = ColorContrast.ratio(Self.layered(Palette.warnText, over: card, traits: traits), card)
            #expect(hook >= ColorContrast.textMinimum, "⚠ on the long hook's chip, contrast \(contrast.rawValue): \(hook)")
            let line = Self.layered(Palette.Editor.accCard, over: Self.layered(Palette.Editor.panel, traits: traits), traits: traits)
            let play = ColorContrast.ratio(Self.layered(Palette.accText, over: line, traits: traits), line)
            #expect(play >= ColorContrast.textMinimum, "▶ on the playing caption line, contrast \(contrast.rawValue): \(play)")
            let glass = Self.layered(Palette.fill, over: Self.layered(Palette.bg, traits: traits), traits: traits)
            let tints = Platform.primary.map { ("\($0)", $0.tint) } + (0..<4).map { ("world \($0)", OnboardingTopic.color(at: $0)) }
            for (name, tint) in tints {
                let chip = Self.layered(tint.opacity(0.22), over: glass, traits: traits)
                let check = ColorContrast.ratio(Self.layered(Palette.ink, over: chip, traits: traits), chip)
                #expect(check >= ColorContrast.componentMinimum, "✓ on the picked \(name) chip, contrast \(contrast.rawValue): \(check)")
            }
            let plan = Self.layered(Palette.surface, traits: traits)
            let badge = Self.layered(Palette.acc, traits: traits)
            #expect(ColorContrast.ratio(badge, plan) >= ColorContrast.componentMinimum, "the plan's ✓ badge on its card, contrast \(contrast.rawValue)")
            let check = ColorContrast.ratio(Self.layered(Palette.accInk, over: badge, traits: traits), badge)
            #expect(check >= ColorContrast.componentMinimum, "the ✓ on the plan's badge, contrast \(contrast.rawValue): \(check)")
        }
    }

    /// `color` as it shows in `traits` laid over `background` (black when none) where it is translucent.
    private static func layered(_ color: Color, over background: ColorContrast.RGB? = nil, traits: UITraitCollection) -> ColorContrast.RGB {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let rgb = ColorContrast.RGB(red: Double(red), green: Double(green), blue: Double(blue))
        return ColorContrast.composite(rgb, alpha: Double(alpha), over: background ?? ColorContrast.RGB(red: 0, green: 0, blue: 0))
    }
}
