//
//  PaletteContrastTests+Takes.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

extension PaletteContrastTests {
    /// The tag on a video's poster ("● POST ›", `TakeStageTag`): each stage's colour reads 4.5:1 on `Palette.Takes.stageTag` laid over the
    /// darkest and the brightest frame, with and without Increase Contrast.
    @Test func theStageTagsReadOverAnyPoster() {
        for contrast in [UIAccessibilityContrast.normal, .high] {
            let traits = UITraitCollection(userInterfaceStyle: .dark).modifyingTraits { $0.accessibilityContrast = contrast }
            for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
                let tag = Self.layered(Palette.Takes.stageTag, over: picture, traits)
                for stage in TakeStage.allCases {
                    let words = ColorContrast.ratio(Self.layered(stage.boardTint, over: tag, traits), tag)
                    #expect(words >= ColorContrast.textMinimum, "\(stage) over \(picture), contrast \(contrast.rawValue): \(words)")
                }
            }
        }
    }

    /// The same tag in a row of the list ("● SAVED ›", "✦ SHARED · TIKTOK"): each stage's text colour reads 4.5:1 on `surface2`, in both
    /// appearances, with and without Increase Contrast.
    @Test func theStageTagsReadInARow() {
        for style in [UIUserInterfaceStyle.dark, .light] {
            for contrast in [UIAccessibilityContrast.normal, .high] {
                let traits = UITraitCollection(userInterfaceStyle: style).modifyingTraits { $0.accessibilityContrast = contrast }
                let row = Self.layered(Palette.surface, over: ColorContrast.RGB(red: 0, green: 0, blue: 0), traits)
                let tag = Self.layered(Palette.surface2, over: row, traits)
                for stage in TakeStage.allCases {
                    let words = ColorContrast.ratio(Self.layered(stage.tint, over: tag, traits), tag)
                    #expect(words >= ColorContrast.textMinimum, "\(stage), style \(style.rawValue), contrast \(contrast.rawValue): \(words)")
                }
            }
        }
    }

    /// The outline of a video in Takes lit after its star or a reminder (`LandingLight`): 3:1 on a list row and on the sky around a card.
    @Test func theLitVideosOutlineShows() {
        for contrast in [UIAccessibilityContrast.normal, .high] {
            let traits = UITraitCollection(userInterfaceStyle: .dark).modifyingTraits { $0.accessibilityContrast = contrast }
            for ground in [Palette.surface, Palette.bg] {
                let background = Self.layered(ground, over: ColorContrast.RGB(red: 0, green: 0, blue: 0), traits)
                let ring = ColorContrast.ratio(Self.layered(Palette.acc, over: background, traits), background)
                #expect(ring >= ColorContrast.componentMinimum, "\(ground), contrast \(contrast.rawValue): \(ring)")
            }
        }
    }

    /// `color` as it shows laid over `background` (its own opacity counted).
    private static func layered(_ color: Color, over background: ColorContrast.RGB, _ traits: UITraitCollection) -> ColorContrast.RGB {
        let resolved = UIColor(color).resolvedColor(with: traits)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let solid = ColorContrast.RGB(red: Double(red), green: Double(green), blue: Double(blue))
        return ColorContrast.composite(solid, alpha: Double(alpha), over: background)
    }
}
