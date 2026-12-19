//
//  PaletteContrastTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The palette against Apple's contrast guidelines (4.5:1 for text, 3:1 for the parts of a control),
/// with and without Increase Contrast. Cue is dark only (v27), so every pair is measured on the night.
@MainActor
@Suite("Palette contrast")
struct PaletteContrastTests {
    private enum Appearance: CaseIterable, CustomStringConvertible {
        case dark, darkIncreased

        var traits: UITraitCollection {
            let contrast: UIAccessibilityContrast = self == .darkIncreased ? .high : .normal
            return UITraitCollection(userInterfaceStyle: .dark).modifyingTraits { traits in
                traits.accessibilityContrast = contrast
            }
        }

        var description: String { self == .dark ? "dark" : "dark + Increase Contrast" }
    }

    /// What a token looks like in an appearance, over `background` when it's translucent.
    private func rgb(_ color: Color, in appearance: Appearance, over background: ColorContrast.RGB? = nil) -> ColorContrast.RGB {
        let resolved = UIColor(color).resolvedColor(with: appearance.traits)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let solid = ColorContrast.RGB(red: Double(red), green: Double(green), blue: Double(blue))
        return ColorContrast.composite(solid, alpha: Double(alpha), over: background ?? ColorContrast.RGB(red: 0, green: 0, blue: 0))
    }

    private func ratio(_ foreground: Color, on background: Color, in appearance: Appearance) -> Double {
        let base = rgb(background, in: appearance)
        return ColorContrast.ratio(rgb(foreground, in: appearance, over: base), base)
    }

    /// `foreground` on a translucent `tint` laid over `surface`.
    private func ratio(_ foreground: Color, onTint tint: Color, over surface: Color, in appearance: Appearance) -> Double {
        let base = rgb(surface, in: appearance)
        let tinted = rgb(tint, in: appearance, over: base)
        return ColorContrast.ratio(rgb(foreground, in: appearance, over: tinted), tinted)
    }

    private let surfaces: [(name: String, color: Color)] = [
        ("bg", Palette.bg), ("surface", Palette.surface), ("surface2", Palette.surface2),
    ]

    /// Plus the one the tiles sit on, for what only has to be seen.
    private let surfacesWithTiles: [(name: String, color: Color)] = [
        ("bg", Palette.bg), ("surface", Palette.surface), ("surface2", Palette.surface2), ("surface3", Palette.surface3),
    ]

    private let textTokens: [(name: String, color: Color)] = [
        ("ink", Palette.ink), ("inkSoft", Palette.inkSoft), ("ink2", Palette.ink2), ("accText", Palette.accText),
        ("warnText", Palette.warnText),
        ("dangerText", Palette.dangerText), ("infoText", Palette.infoText), ("successText", Palette.successText),
        ("aiText", Palette.aiText), ("aiTextStrong", Palette.aiTextStrong),
    ]

    private let tertiaryToken: [(name: String, color: Color)] = [("ink3", Palette.ink3)]

    // MARK: - Text

    @Test func textTokensMeetTheTextMinimumOnEverySurface() {
        for appearance in Appearance.allCases {
            for token in textTokens {
                for surface in surfaces {
                    let value = ratio(token.color, on: surface.color, in: appearance)
                    #expect(
                        value >= ColorContrast.textMinimum,
                        "\(token.name) on \(surface.name), \(appearance): \(value.formatted(.number.precision(.fractionLength(2))))"
                    )
                }
            }
        }
    }

    /// Where hints and mono labels sit in the app: the sheets and the soft control fill are lighter than the page.
    @Test func secondaryInkReadsOnTheLighterFillsItSitsOn() {
        let fills: [(name: String, color: Color)] = [
            ("sheetNight", Palette.sheetNight), ("fill", Palette.fill),
        ]
        for appearance in Appearance.allCases {
            for fill in fills {
                let value = ratio(Palette.ink2, on: fill.color, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "ink2 on \(fill.name), \(appearance): \(value)")
            }
        }
    }

    /// The reminder sheet and a tool's introduction (`ReminderSheet`, `FeatureIntroSheet`): their words on the sheet's night, the "past" warning
    /// included, and the tool's icon (3:1, it informs) on its tile.
    @Test func theNotificationSheetsReadOnTheirNight() {
        for appearance in Appearance.allCases {
            for (name, token) in [("ink", Palette.ink), ("ink2", Palette.ink2), ("warnText", Palette.warnText)] {
                let value = ratio(token, on: Palette.sheetNight, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "\(name) on sheetNight, \(appearance): \(value)")
            }
            #expect(ratio(Palette.aiText, on: Palette.surface2, in: appearance) >= 3, "the tool's icon, \(appearance)")
            #expect(ratio(Palette.accInk, on: Palette.acc, in: appearance) >= ColorContrast.textMinimum, "a routine day picked, \(appearance)")
            #expect(ratio(Palette.ink, on: Palette.surface3, in: appearance) >= ColorContrast.textMinimum, "a routine day not picked, \(appearance)")
        }
    }

    /// The practice's "✦ PRACTICE · NOT RECORDING" notice: its words and its star on the solid capsule, over any camera picture.
    @Test func thePracticeNoticeReadsOnItsSolidCapsule() {
        for appearance in Appearance.allCases {
            #expect(ratio(Palette.aiTextStrong, on: Palette.surface3, in: appearance) >= ColorContrast.textMinimum, "the notice, \(appearance)")
            #expect(ratio(Palette.Flight.lilac, on: Palette.surface3, in: appearance) >= ColorContrast.componentMinimum, "its star, \(appearance)")
        }
    }

    @Test func inkAndSecondaryInkAlsoReadOnTheTileSurface() {
        for appearance in Appearance.allCases {
            for token in [Palette.ink, Palette.ink2] {
                #expect(ratio(token, on: Palette.surface3, in: appearance) >= ColorContrast.textMinimum, "\(appearance)")
            }
        }
    }

    @Test func coloredTextReadsOnItsOwnSoftFill() {
        let pairs: [(name: String, text: Color, tint: Color)] = [
            ("accText", Palette.accText, Palette.accSoft), ("warnText", Palette.warnText, Palette.warnSoft),
            ("infoText", Palette.infoText, Palette.infoSoft), ("dangerText", Palette.dangerText, Palette.dangerSoft),
            ("aiText", Palette.aiText, Palette.aiFill), ("aiTextStrong", Palette.aiTextStrong, Palette.aiFill),
        ]
        for appearance in Appearance.allCases {
            for pair in pairs {
                for surface in surfaces {
                    let value = ratio(pair.text, onTint: pair.tint, over: surface.color, in: appearance)
                    #expect(value >= ColorContrast.textMinimum, "\(pair.name) on its fill over \(surface.name), \(appearance): \(value)")
                }
            }
        }
    }

    // MARK: - Fills with text on them

    @Test func labelsOnTheBrightFillsAreReadable() {
        for appearance in Appearance.allCases {
            #expect(ratio(Palette.accInk, on: Palette.acc, in: appearance) >= ColorContrast.textMinimum, "accInk on acc, \(appearance)")
            #expect(ratio(Palette.accInk, on: Palette.warn, in: appearance) >= ColorContrast.textMinimum, "accInk on warn, \(appearance)")
            #expect(ratio(.white, on: Palette.dangerFill, in: appearance) >= ColorContrast.textMinimum, "white on dangerFill, \(appearance)")
            #expect(ratio(Palette.inkOnLight, on: .white, in: appearance) >= ColorContrast.textMinimum, "inkOnLight on a white chip, \(appearance)")
            #expect(ratio(Palette.bg, on: Palette.ink, in: appearance) >= ColorContrast.textMinimum, "a selected chip, \(appearance)")
            #expect(ratio(.white, on: Palette.neutralAction, in: appearance) >= ColorContrast.textMinimum, "white on neutralAction, \(appearance)")
            #expect(ratio(.white, on: Palette.Takes.shareAction, in: appearance) >= ColorContrast.textMinimum, "white on the Share action, \(appearance)")
            // v26 controls: the selected chip and the selected segment, with the text they carry.
            #expect(ratio(Palette.chipOnInk, on: Palette.chipOn, in: appearance) >= ColorContrast.textMinimum, "the selected chip, \(appearance)")
            #expect(ratio(Palette.ink, on: Palette.segmentOn, in: appearance) >= ColorContrast.textMinimum, "the selected segment, \(appearance)")
            #expect(ratio(Palette.ink, on: Palette.fill, in: appearance) >= ColorContrast.textMinimum, "an unselected chip, \(appearance)")
        }
    }

    /// The selected chip also has to stand out from the surface it sits on, as an outline would (3:1).
    @Test func theSelectedChipStandsOutFromEverySurface() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                #expect(ratio(Palette.chipOn, on: surface.color, in: appearance) >= ColorContrast.componentMinimum, "\(surface.name), \(appearance)")
            }
        }
    }

    /// Night glass (bars, floating controls) over the app's background: every text token reads on it.
    @Test func textReadsOnNightGlass() {
        for appearance in Appearance.allCases {
            for token in textTokens {
                let value = ratio(token.color, onTint: Palette.glassFill, over: Palette.bg, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "\(token.name) on night glass, \(appearance): \(value)")
            }
        }
    }

    // MARK: - Parts of controls

    @Test func tertiaryInkIsAtLeastAVisibleOutlineOnEverySurface() {
        for appearance in Appearance.allCases {
            for surface in surfacesWithTiles {
                let value = ratio(Palette.ink3, on: surface.color, in: appearance)
                #expect(value >= ColorContrast.componentMinimum, "ink3 on \(surface.name), \(appearance): \(value)")
            }
        }
    }

    @Test func theSwipeToRecordKeepsItsWhiteLabelReadable() {
        for appearance in Appearance.allCases {
            #expect(ratio(.white, on: Palette.accAction, in: appearance) >= ColorContrast.textMinimum, "white on accAction, \(appearance)")
        }
    }

    // MARK: - Cards

    /// The prompt box: the title sits where the golden light is brightest (34%), the caption and the
    /// description where it is dimmer (13%), and the field is sunk into it..
    @Test func thePromptBoxReadsOverItsGoldenWash() {
        for appearance in Appearance.allCases {
            for base in [Palette.surface, Palette.surface2] {
                let card = rgb(base, in: appearance)
                let bright = rgb(Palette.acc.opacity(0.34), in: appearance, over: card)
                let dim = rgb(Palette.acc.opacity(0.13), in: appearance, over: card)
                #expect(ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: bright), bright) >= ColorContrast.textMinimum, "the title, \(appearance)")
                let field = rgb(Palette.insetField, in: appearance, over: dim)
                for token in [Palette.ink, Palette.ink2] {
                    let text = rgb(token, in: appearance, over: field)
                    #expect(ColorContrast.ratio(text, field) >= ColorContrast.textMinimum, "text in the field, \(appearance)")
                }
            }
        }
    }

    /// The panels under Quick edit's timeline.
    @Test func theEditorsPanelReads() {
        for appearance in Appearance.allCases {
            for token in textTokens {
                let value = ratio(token.color, on: Palette.Editor.panel, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "\(token.name) on the panel, \(appearance): \(value)")
            }
            #expect(
                ratio(Palette.Editor.laneGhostBorder, on: Palette.Editor.panel, in: appearance) >= ColorContrast.componentMinimum,
                "a dashed outline, \(appearance)"
            )
            // Text style and Caption style: the expand button's arrows, and the scope's and the
            // captions action's label on their gray (ink on `fill`, over the panel); an unpicked
            // segment is ink2 on the same gray.
            for token in [("ink", Palette.ink), ("ink2", Palette.ink2)] {
                let onFill = ratio(token.1, onTint: Palette.fill, over: Palette.Editor.panel, in: appearance)
                #expect(onFill >= ColorContrast.textMinimum, "\(token.0) on fill over the panel, \(appearance): \(onFill)")
            }
        }
    }

    /// The first voyage: its tips (text on `aiFill` over `surface`, the step's row in the list the same) and its card (`surface`).
    @Test func theFirstVoyageReadsOnItsTipsAndItsCard() {
        for appearance in Appearance.allCases {
            for token in [("ink", Palette.ink), ("ink2", Palette.ink2), ("aiText", Palette.aiText)] {
                let onTip = ratio(token.1, onTint: Palette.aiFill, over: Palette.surface, in: appearance)
                #expect(onTip >= ColorContrast.textMinimum, "\(token.0) on a tip, \(appearance): \(onTip)")
                let onSheet = ratio(token.1, onTint: Palette.aiFill, over: Palette.sheetNight, in: appearance)
                #expect(onSheet >= ColorContrast.textMinimum, "\(token.0) on the next step's row, \(appearance): \(onSheet)")
                let onCard = ratio(token.1, on: Palette.surface, in: appearance)
                #expect(onCard >= ColorContrast.textMinimum, "\(token.0) on the card, \(appearance): \(onCard)")
            }
            // The segments: done (yellow) against the track, as a part of a control.
            #expect(ratio(Palette.acc, on: Palette.surface3, in: appearance) >= ColorContrast.componentMinimum, "a done segment, \(appearance)")
        }
    }

    /// Background's Cutout card (and the tiles): text on `panelCard` over the panel, and the segmented control's gray inside the card.
    @Test func theBackgroundPanelsCutoutCardReads() {
        for appearance in Appearance.allCases {
            let panel = rgb(Palette.Editor.panel, in: appearance)
            let card = rgb(Palette.Editor.panelCard, in: appearance, over: panel)
            let well = rgb(Palette.fill, in: appearance, over: card)
            for token in [("ink", Palette.ink), ("ink2", Palette.ink2), ("accText", Palette.accText), ("warnText", Palette.warnText)] {
                let onCard = ColorContrast.ratio(rgb(token.1, in: appearance, over: card), card)
                #expect(onCard >= ColorContrast.textMinimum, "\(token.0) on the card, \(appearance): \(onCard)")
            }
            for token in [("ink", Palette.ink), ("ink2", Palette.ink2)] {
                let inWell = ColorContrast.ratio(rgb(token.1, in: appearance, over: well), well)
                #expect(inWell >= ColorContrast.textMinimum, "\(token.0) in the segmented well on the card, \(appearance): \(inWell)")
            }
        }
    }

    /// Caption line › More › Word timing, on every card a line can have (plain, playing, one of several picked): a measured
    /// word on its gray, an estimated word and its dashed edge, and the yellow handle between two words.
    @Test func theWordTimingStripReadsOnTheLineCard() {
        for appearance in Appearance.allCases {
            let panel = rgb(Palette.Editor.panel, in: appearance)
            let cards = [
                ("card", rgb(Palette.Editor.panelCard, in: appearance, over: panel)),
                ("playing card", rgb(Palette.Editor.accCard, in: appearance, over: panel)),
                ("picked card", rgb(Palette.surface2, in: appearance, over: panel)),
            ]
            for (name, card) in cards {
                let cell = rgb(Palette.segmentOn, in: appearance, over: card)
                let measured = ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: cell), cell)
                #expect(measured >= ColorContrast.textMinimum, "a measured word on the \(name), \(appearance): \(measured)")
                let estimated = ColorContrast.ratio(rgb(Palette.ink2, in: appearance, over: card), card)
                #expect(estimated >= ColorContrast.textMinimum, "an estimated word and its edge on the \(name), \(appearance): \(estimated)")
                let handle = ColorContrast.ratio(rgb(Palette.acc, in: appearance, over: card), card)
                #expect(handle >= ColorContrast.componentMinimum, "a word handle on the \(name), \(appearance): \(handle)")
            }
        }
    }

    /// The quieter line on a yellow button reads on it.
    @Test func theSecondLineOnAYellowButtonReads() {
        for appearance in Appearance.allCases {
            let measured = ratio(Palette.accInk2, on: Palette.acc, in: appearance)
            #expect(measured >= ColorContrast.textMinimum, "accInk2 on acc, \(appearance): \(measured)")
        }
    }

    /// The editor's picked tiles (a motion preset, a template, a transition): the yellow tint over the panel and the card, its
    /// name and icon on it.
    @Test func theEditorsPickedTilesRead() {
        for appearance in Appearance.allCases {
            let panel = rgb(Palette.Editor.panel, in: appearance)
            for (name, under) in [("panel", panel), ("card", rgb(Palette.Editor.panelCard, in: appearance, over: panel))] {
                let tile = rgb(Palette.Editor.accTile, in: appearance, over: under)
                for token in [("accText", Palette.accText), ("ink", Palette.ink), ("ink2", Palette.ink2)] {
                    let measured = ColorContrast.ratio(rgb(token.1, in: appearance, over: tile), tile)
                    #expect(measured >= ColorContrast.textMinimum, "\(token.0) on a picked tile over the \(name), \(appearance): \(measured)")
                }
            }
        }
    }

    @Test func settingsSheetsOverTheCameraRead() {
        for appearance in Appearance.allCases {
            for token in textTokens {
                let value = ratio(token.color, on: Palette.sheetGlass, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "\(token.name) on the glass sheet, \(appearance): \(value)")
            }
        }
    }

    @Test func aPressedOrOpenControlKeepsItsLabelReadable() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                let base = rgb(surface.color, in: appearance)
                let fill = rgb(Palette.overlayFill, in: appearance, over: base)
                #expect(ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: fill), fill) >= ColorContrast.textMinimum, "\(surface.name), \(appearance)")
            }
            // A picked tile.
            #expect(ratio(Palette.ink, on: Palette.surface3, in: appearance) >= ColorContrast.textMinimum, "a picked tile, \(appearance)")
        }
    }

    /// The meters (length, free exports): their fills are what the eye reads, so they need 3:1 on their track.
    @Test func meterFillsStandOutFromTheirTrack() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                let base = rgb(surface.color, in: appearance)
                let track = rgb(Palette.fill, in: appearance, over: base)
                for fill in [Palette.accText, Palette.warnText] {
                    let value = ColorContrast.ratio(rgb(fill, in: appearance, over: track), track)
                    #expect(value >= ColorContrast.componentMinimum, "a meter on \(surface.name), \(appearance): \(value)")
                }
            }
        }
    }

    // MARK: - Increase Contrast

    @Test func increaseContrastIsStrongerNotWeaker() {
        for (normal, increased) in [(Appearance.dark, Appearance.darkIncreased)] {
            for token in textTokens + tertiaryToken {
                for surface in surfaces {
                    let before = ratio(token.color, on: surface.color, in: normal)
                    let after = ratio(token.color, on: surface.color, in: increased)
                    #expect(after >= before - 0.001, "\(token.name) on \(surface.name), \(normal) → \(increased): \(before) → \(after)")
                }
            }
        }
    }

    @Test func theSecondaryTextStepsUpWithIncreaseContrast() {
        for (normal, increased) in [(Appearance.dark, Appearance.darkIncreased)] {
            #expect(ratio(Palette.ink2, on: Palette.surface, in: increased) > ratio(Palette.ink2, on: Palette.surface, in: normal))
            #expect(ratio(Palette.inkSoft, on: Palette.surface, in: increased) > ratio(Palette.inkSoft, on: Palette.surface, in: normal))
            #expect(ratio(Palette.ink3, on: Palette.surface, in: increased) > ratio(Palette.ink3, on: Palette.surface, in: normal))
        }
    }

    // MARK: - The editor (always dark)

    /// The tracks under the video, each strip with a touch of its colour (the current one's more), or the yellow-ringed one of
    /// a track whose tools are open.
    private var everyStrip: [(lane: TimelineLane, strip: ColorContrast.RGB)] {
        let lanes: [TimelineLane] = [.media, .blur, .text, .captions, .music, .voiceOver, .audio]
        var strips: [(TimelineLane, ColorContrast.RGB)] = []
        for lane in lanes {
            // A track whose tools are open is tinted as the current one (its ring is `theLitTracksRingShows`).
            for isCurrent in [false, true] {
                strips.append((lane, rgb(Color(uiColor: TimelineLaneTint.strip(of: lane, isCurrent: isCurrent)), in: .dark)))
            }
        }
        return strips
    }

    @Test func theEditorsHintsAndIconsReadOnTheirTracks() {
        for (lane, background) in everyStrip {
            let hint = rgb(Palette.Editor.laneHintInk, in: .dark, over: background)
            #expect(ColorContrast.ratio(hint, background) >= ColorContrast.textMinimum, "the hint on an empty \(lane) track")
        }
    }

    /// A track whose tools are open lights up with a ring of its hue (a state, WCAG 1.4.11): 3:1 against its strip and the
    /// timeline's black around it.
    @Test func theLitTracksRingShows() {
        let lanes: [TimelineLane] = [.media, .blur, .text, .captions, .music, .voiceOver, .audio]
        let black = ColorContrast.RGB(red: 0, green: 0, blue: 0)
        for lane in lanes {
            let strip = rgb(Color(uiColor: TimelineLaneTint.strip(of: lane, isCurrent: true)), in: .dark)
            for background in [strip, black] {
                let ring = rgb(Color(uiColor: TimelineLaneTint.litRing(of: lane)), in: .dark, over: background)
                #expect(ColorContrast.ratio(ring, background) >= ColorContrast.componentMinimum, "\(lane)'s ring")
            }
        }
    }

    /// A toolbar switch while on (Show, Compare): the accent's square on the bar, its icon on it (its name is `accText` on `bg`).
    @Test func theToolbarsLitSwitchShows() {
        for appearance in Appearance.allCases {
            #expect(ratio(Palette.acc, on: Palette.bg, in: appearance) >= ColorContrast.componentMinimum, "acc on bg, \(appearance)")
            // The outline of a video in Takes lit after its star or a reminder (`LandingLight`), on a list row.
            #expect(ratio(Palette.acc, on: Palette.surface, in: appearance) >= ColorContrast.componentMinimum, "acc on surface, \(appearance)")
            #expect(ratio(Palette.accInk, on: Palette.acc, in: appearance) >= ColorContrast.componentMinimum, "accInk on acc, \(appearance)")
        }
    }

    /// The gutter's cell (`Palette.bg`): each track's icon in its ink, and the current one's icon and ▾ (a control) on the
    /// square of its hue, pressed (or its tools open) or not.
    @Test func theTrackChooserReadsInTheGutter() {
        let lanes: [TimelineLane] = [.media, .blur, .text, .captions, .music, .voiceOver, .audio]
        for appearance in [Appearance.dark, Appearance.darkIncreased] {
            let cell = rgb(Palette.bg, in: appearance)
            for lane in lanes {
                let squares = [false, true].map { rgb(TimelineLaneTint.square(of: lane, pressed: $0), in: appearance, over: cell) }
                for background in [cell] + squares {
                    let chevron = rgb(TimelineLaneTint.ink(of: lane), in: appearance, over: background)
                    #expect(ColorContrast.ratio(chevron, background) >= ColorContrast.componentMinimum, "\(lane), \(appearance)")
                }
            }
        }
    }

    /// v26 lanes: each track's ink on its own fill, over the strips its items sit on (untinted, tinted with its colour, the
    /// current track's tinted twice as much, and lit with its tools open).
    @Test func theLanesInksReadOnTheirFills() {
        let lanes: [(name: String, lane: TimelineLane, fill: Color, ink: Color)] = [
            ("Aa", .text, Palette.Editor.laneText, Palette.Editor.laneTextInk),
            ("Aa selected", .text, Palette.Editor.laneTextSelected, Palette.Editor.laneTextInk),
            ("captions", .captions, Palette.Editor.laneCaption, Palette.Editor.laneCaptionInk),
            ("music", .music, Palette.Editor.laneMusic, Palette.Editor.laneMusicInk),
            ("voice-over", .voiceOver, Palette.Editor.laneVoiceOver, Palette.Editor.laneVoiceOverInk),
            ("overlay", .media, Palette.Editor.laneMedia, Palette.Editor.laneMediaInk),
            ("blur area", .blur, Palette.Editor.laneBlur, Palette.Editor.laneBlurInk),
        ]
        for lane in lanes {
            let strips = [rgb(Palette.Editor.laneStrip, in: .dark)] + everyStrip.filter { $0.lane == lane.lane }.map(\.strip)
            for base in strips {
                let fill = rgb(lane.fill, in: .dark, over: base)
                let ink = rgb(lane.ink, in: .dark, over: fill)
                #expect(ColorContrast.ratio(ink, fill) >= ColorContrast.textMinimum, "\(lane.name) on its lane")
            }
        }
    }

    /// The platform's recommendation over the camera: violet gradient (90% over black), its lines in
    /// `aiTextStrong`, the title and the icon's glyph. The warning card is night, with `ink2` lines.
    @Test func theCardsOverTheCameraReadOnTheirOwnFills() {
        let black = ColorContrast.RGB(red: 0, green: 0, blue: 0)
        for fill in [Palette.Camera.recommendationTop, Palette.Camera.recommendationBottom] {
            let card = rgb(fill, in: .dark, over: black)
            #expect(ColorContrast.ratio(rgb(Palette.aiTextStrong, in: .dark, over: card), card) >= ColorContrast.textMinimum, "a line on the recommendation")
            #expect(ColorContrast.ratio(rgb(Palette.ink, in: .dark, over: card), card) >= ColorContrast.textMinimum, "the title on the recommendation")
            let disc = rgb(Palette.Camera.recommendationIconFill, in: .dark, over: card)
            #expect(ColorContrast.ratio(rgb(Palette.Camera.recommendationIcon, in: .dark, over: disc), disc) >= ColorContrast.componentMinimum, "the icon")
        }
        let warning = rgb(Palette.warningCard, in: .dark, over: black)
        for token in [Palette.ink, Palette.ink2, Palette.warnText] {
            #expect(ColorContrast.ratio(rgb(token, in: .dark, over: warning), warning) >= ColorContrast.textMinimum, "the warning card")
        }
    }

    /// The toolbar's HUD and chips sit on the solid night glass (88%) over a bright camera feed.
    @Test func theToolbarsTextReadsOnSolidNightGlassOverAnyFeed() {
        for feed in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let glass = ColorContrast.composite(ColorContrast.RGB(hex: 0x0E101C), alpha: 0.88, over: feed)
            for token in [Palette.ink, Palette.ink2, Palette.accText] {
                let text = rgb(token, in: .dark, over: glass)
                #expect(ColorContrast.ratio(text, glass) >= ColorContrast.textMinimum, "text on solid glass")
            }
        }
    }

    /// Cover Studio's crop guide label (white on its dark pill over the shade) and the dashed outline of a photo or video on
    /// the preview (white over its dark halo), on the worst picture: white. The outline is a control boundary (3:1).
    @Test func theCoverGuidesAndOverlayOutlinesReadOnAnyPicture() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let shaded = rgb(Palette.Editor.cropShade, in: .dark, over: picture)
            let pill = rgb(Palette.Editor.cropLabel, in: .dark, over: shaded)
            let label = ColorContrast.ratio(rgb(Palette.ink, in: .dark, over: pill), pill)
            #expect(label >= ColorContrast.textMinimum, "crop label: \(label)")
            // The halo is a 1.5 pt shadow right under the line: the line is read against it.
            let halo = rgb(Palette.Editor.overlayOutlineHalo, in: .dark, over: picture)
            let outline = ColorContrast.ratio(rgb(Palette.Editor.overlayOutline, in: .dark, over: halo), halo)
            #expect(outline >= 3, "overlay outline: \(outline)")
        }
    }

    /// Voice-over's script over the preview: every colour the teleprompter offers on its scrim, and the "Paused" badge (ink on a
    /// second scrim), over the worst picture (white) and a black one.
    @Test func theNarrationScriptReadsOverAnyPicture() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let scrim = rgb(Palette.Editor.narrationScrim, in: .dark, over: picture)
            for color in PrompterTextColor.allCases {
                let measured = ColorContrast.ratio(rgb(color.color, in: .dark, over: scrim), scrim)
                #expect(measured >= ColorContrast.textMinimum, "\(color.label) over the scrim: \(measured)")
            }
            let badge = rgb(Palette.Editor.narrationScrim, in: .dark, over: scrim)
            for appearance in Appearance.allCases {
                let paused = ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: badge), badge)
                #expect(paused >= ColorContrast.textMinimum, "Paused, \(appearance): \(paused)")
            }
        }
    }

    /// The preview's "Original" and "Original audio" badges (◐ held or on) and the full screen arrow (`PreviewFullScreenArrow`, the same `ink`):
    /// the words and the icons on the badge's pill, over the worst picture (white) and a black one.
    @Test func theOriginalBadgesReadOverAnyPicture() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let pill = rgb(Palette.Takes.durationBadge, in: .dark, over: picture)
            for appearance in Appearance.allCases {
                let words = ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: pill), pill)
                #expect(words >= ColorContrast.textMinimum, "Original, \(appearance): \(words)")
                let icon = ColorContrast.ratio(rgb(Palette.accText, in: appearance, over: pill), pill)
                #expect(icon >= 3, "◐ icon, \(appearance): \(icon)")
            }
        }
    }

    /// Blur area and Mask: the "Not tracked here" tag (warning words on the toast's pill), the picked area's outline (yellow, or
    /// dashed orange where it isn't tracked) and the mask's, ringed in the outlines' dark halo over any picture (parts that
    /// inform, 3:1), a Blur area's name on its dark badge over the orange hatch, and the status card's ✓ and ! on the panel's card.
    @Test func theBlurAndMaskMarksRead() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let pill = rgb(Palette.Toast.fill, in: .dark, over: picture)
            for appearance in Appearance.allCases {
                let words = ColorContrast.ratio(rgb(Palette.warnText, in: appearance, over: pill), pill)
                #expect(words >= ColorContrast.textMinimum, "Not tracked here, \(appearance): \(words)")
            }
            let halo = rgb(Palette.Editor.overlayOutlineHalo, in: .dark, over: picture)
            for (name, outline) in [("yellow", Palette.acc), ("orange", Palette.warnText), ("white", Palette.Editor.overlayOutline)] {
                let line = ColorContrast.ratio(rgb(outline, in: .dark, over: picture), picture)
                let ring = ColorContrast.ratio(halo, picture)
                let onRing = ColorContrast.ratio(rgb(outline, in: .dark, over: halo), halo)
                #expect(max(line, ring) >= ColorContrast.componentMinimum && onRing >= ColorContrast.componentMinimum, "\(name) outline over \(picture)")
            }
        }
        // The bar's name: white on the black badge (70%) over the hatch's orange stripe.
        let stripe = rgb(Palette.Editor.blurUncheckedStripe, in: .dark, over: rgb(Palette.Editor.laneStrip, in: .dark))
        let badge = rgb(Color.black.opacity(0.7), in: .dark, over: stripe)
        #expect(ColorContrast.ratio(rgb(Color.white, in: .dark, over: badge), badge) >= ColorContrast.textMinimum, "a Blur area's name on the hatch")
        for appearance in Appearance.allCases {
            let panel = rgb(Palette.Editor.panel, in: appearance)
            let card = rgb(Palette.Editor.panelCard, in: appearance, over: panel)
            #expect(ColorContrast.ratio(rgb(Palette.successText, in: appearance, over: card), card) >= ColorContrast.componentMinimum, "✓ tracked")
            #expect(ColorContrast.ratio(rgb(Palette.warnText, in: appearance, over: card), card) >= ColorContrast.textMinimum, "! not tracked")
        }
    }

    /// The split screen on the preview, over a white or a black picture: the picked area's name (ink on the badge's pill), the
    /// picked area's yellow outline and the seam's yellow grip ringed in the outlines' dark halo (parts that inform, 3:1), and the
    /// ▶ of a part's preview.
    @Test func theSplitScreenMarksReadOverAnyPicture() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let pill = rgb(Palette.Takes.durationBadge, in: .dark, over: picture)
            let name = ColorContrast.ratio(rgb(Palette.ink, in: .dark, over: pill), pill)
            #expect(name >= ColorContrast.textMinimum, "area name over \(picture): \(name)")
            let halo = rgb(Palette.Editor.overlayOutlineHalo, in: .dark, over: picture)
            let yellow = ColorContrast.ratio(rgb(Palette.acc, in: .dark, over: picture), picture)
            let ring = ColorContrast.ratio(halo, picture)
            #expect(max(yellow, ring) >= ColorContrast.componentMinimum, "seam grip over \(picture): \(yellow) / \(ring)")
            let gripOnRing = ColorContrast.ratio(rgb(Palette.acc, in: .dark, over: halo), halo)
            #expect(gripOnRing >= ColorContrast.componentMinimum, "seam grip on its ring: \(gripOnRing)")
        }
    }

    /// A style card's marks over the take's frame (dimmed under the sample), white or black: "Default" and the ★ on their dark
    /// fill read as text; the ✓ badge (yellow, ringed dark) stands out from the frame as a part that informs (3:1) and its check
    /// reads on its yellow.
    @Test func theStyleCardMarksReadOverAnyFrame() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            let frame = rgb(Palette.Editor.presetCardDim, in: .dark, over: picture)
            let badge = rgb(Palette.Editor.presetCardBadge, in: .dark, over: frame)
            for appearance in Appearance.allCases {
                let words = ColorContrast.ratio(rgb(Palette.chipOn, in: appearance, over: badge), badge)
                #expect(words >= ColorContrast.textMinimum, "Default and ★ over \(picture), \(appearance): \(words)")
                let yellow = ColorContrast.ratio(rgb(Palette.acc, in: appearance, over: frame), frame)
                let ring = ColorContrast.ratio(badge, frame)
                #expect(max(yellow, ring) >= ColorContrast.componentMinimum, "✓ badge over \(picture), \(appearance): \(yellow) / \(ring)")
                #expect(ratio(Palette.accInk, on: Palette.acc, in: appearance) >= ColorContrast.textMinimum)
            }
        }
    }

    /// The Low Power Mode notice over the preview: its title, its sentence and ✕ on the toasts' pill, over a white or a black
    /// picture; the battery is an icon that informs (3:1).
    @Test func theLowPowerNoticeReadsOverAnyPicture() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            for appearance in Appearance.allCases {
                let fill = rgb(Palette.Toast.fill, in: appearance, over: picture)
                for (name, color) in [("title", Palette.ink), ("sentence and ✕", Palette.ink2)] {
                    let words = ColorContrast.ratio(rgb(color, in: appearance, over: fill), fill)
                    #expect(words >= ColorContrast.textMinimum, "\(name), \(appearance): \(words)")
                }
                let icon = ColorContrast.ratio(rgb(Palette.accText, in: appearance, over: fill), fill)
                #expect(icon >= 3, "battery, \(appearance): \(icon)")
            }
        }
    }

    /// The work pill over the preview (`EditorWorkPill`): "Reversing · 40%" and Cancel are words on the toasts' pill, the
    /// yellow ring that fills a control part (3:1), over a white or a black picture.
    @Test func theWorkPillReadsOverAnyPicture() {
        for picture in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            for appearance in Appearance.allCases {
                let fill = rgb(Palette.Toast.fill, in: appearance, over: picture)
                for (name, color) in [("label", Palette.ink), ("Cancel", Palette.accText)] {
                    let words = ColorContrast.ratio(rgb(color, in: appearance, over: fill), fill)
                    #expect(words >= ColorContrast.textMinimum, "\(name), \(appearance): \(words)")
                }
                let ring = ColorContrast.ratio(rgb(Palette.Toast.ring, in: appearance, over: fill), fill)
                #expect(ring >= 3, "ring, \(appearance): \(ring)")
            }
        }
    }

    /// A toast (`ToastView`), the same over any screen because its pill is opaque: the message (4.5:1), "Undo" in black on the yellow
    /// and the yellow on the pill (a control, 3:1), each kind's disc on the pill and its black glyph on the disc (icons that inform,
    /// 3:1), the working ring on the pill, and the rim against the app's ground, so the pill never melts into a dark screen (3:1).
    @Test func theToastReadsOverAnyScreen() {
        for appearance in Appearance.allCases {
            let fill = rgb(Palette.Toast.fill, in: appearance)
            let message = ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: fill), fill)
            #expect(message >= ColorContrast.textMinimum, "message, \(appearance): \(message)")
            #expect(ratio(Palette.accInk, on: Palette.acc, in: appearance) >= ColorContrast.textMinimum)
            let button = ColorContrast.ratio(rgb(Palette.acc, in: appearance, over: fill), fill)
            #expect(button >= ColorContrast.componentMinimum, "Undo on the pill, \(appearance): \(button)")
            for (name, disc) in [("✓", Palette.Toast.done), ("★", Palette.Toast.cue), ("!", Palette.Toast.problem)] {
                let onPill = ColorContrast.ratio(rgb(disc, in: appearance, over: fill), fill)
                #expect(onPill >= ColorContrast.componentMinimum, "\(name) disc, \(appearance): \(onPill)")
                let glyph = ratio(Palette.Toast.glyph, on: disc, in: appearance)
                #expect(glyph >= ColorContrast.componentMinimum, "\(name) glyph, \(appearance): \(glyph)")
            }
            let ring = ColorContrast.ratio(rgb(Palette.Toast.ring, in: appearance, over: fill), fill)
            #expect(ring >= ColorContrast.componentMinimum, "ring, \(appearance): \(ring)")
            let ground = rgb(Palette.bg, in: appearance)
            let rim = ColorContrast.ratio(rgb(Palette.Toast.rim, in: appearance, over: fill), ground)
            #expect(rim >= ColorContrast.componentMinimum, "rim on the app's ground, \(appearance): \(rim)")
        }
    }

    /// The star's words over its cover (84% of `transitionCover`, 09 §8) on whatever the screen behind it shows: black, and at worst white.
    @Test func theStarsWordsReadOverItsCoverOnAnyScreen() {
        let words: [(name: String, color: Color)] = [
            ("the title", Palette.ink), ("the idea and Cancel", Palette.Scripts.transitionInk), ("the phrase", Palette.Scripts.transitionPhrase),
            ("the percentage", Palette.ink2),
        ]
        for screen in [ColorContrast.RGB(red: 0, green: 0, blue: 0), ColorContrast.RGB(red: 1, green: 1, blue: 1)] {
            for appearance in Appearance.allCases {
                let cover = ColorContrast.composite(rgb(Palette.Scripts.transitionCover, in: appearance), alpha: 0.84, over: screen)
                for word in words {
                    let measured = ColorContrast.ratio(rgb(word.color, in: appearance, over: cover), cover)
                    #expect(measured >= ColorContrast.textMinimum, "\(word.name), \(appearance): \(measured)")
                }
            }
        }
    }

    /// "✦ Drafting in your voice 42%": the page's pill, its words on the violet fill over the page.
    @Test func theWritingPillReadsOnItsFill() {
        for appearance in Appearance.allCases {
            let measured = ratio(Palette.aiTextStrong, onTint: Palette.Page.writingPillFill, over: Palette.bg, in: appearance)
            #expect(measured >= ColorContrast.textMinimum, "\(appearance): \(measured)")
        }
    }

    // MARK: - v29

    /// Colored text inside a chip: the ink on the chip's fill, over each surface it can sit on.
    @Test func theStateChipsReadOnTheirFillsOverEverySurface() {
        let chips: [(name: String, ink: Color, fill: Color)] = [
            ("READY", Palette.Page.stateReadyInk, Palette.Page.stateReadyFill), ("DRAFT", Palette.Page.stateDraftInk, Palette.Page.stateDraftFill),
            ("RECORDED", Palette.Page.stateRecordedInk, Palette.Page.stateRecordedFill),
        ]
        for appearance in Appearance.allCases {
            for chip in chips {
                for surface in surfaces {
                    let value = ratio(chip.ink, onTint: chip.fill, over: surface.color, in: appearance)
                    #expect(value >= ColorContrast.textMinimum, "\(chip.name) on \(surface.name), \(appearance): \(value)")
                }
            }
            #expect(ratio(Palette.Scripts.adTagInk, on: Palette.Scripts.adTagFill, in: appearance) >= ColorContrast.textMinimum, "the #AD tag, \(appearance)")
        }
    }

    /// A cue in the prompter over the camera's worst scene (white, the window's shade at 0%) and over Studio's black.
    @Test func theAICoachCuesReadOverAnyCameraScene() {
        for appearance in Appearance.allCases {
            for scene in [ColorContrast.RGB(red: 1, green: 1, blue: 1), ColorContrast.RGB(red: 0, green: 0, blue: 0)] {
                let tag = rgb(PrompterParagraphs.cueBackground, in: appearance, over: scene)
                #expect(ColorContrast.ratio(rgb(Palette.accText, in: appearance, over: tag), tag) >= ColorContrast.textMinimum, "\(scene), \(appearance)")
            }
        }
    }

    /// A cue on the script page: its name and symbol in `chipInk` on the chip's 14% yellow, over the page or a card.
    @Test func theCueChipsReadOnTheirFill() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                let value = ratio(Palette.Cues.chipInk, onTint: Palette.Cues.chipFill, over: surface.color, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "a cue chip on \(surface.name), \(appearance): \(value)")
            }
        }
    }

    @Test func textRewrittenByTheAIReadsBeforeItIsKept() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                let value = ratio(Palette.Page.aiReplacedInk, onTint: Palette.Page.aiReplacedFill, over: surface.color, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "pending AI text on \(surface.name), \(appearance): \(value)")
            }
        }
    }

    /// The AI bar over a selection (a night violet at 97%, over the page or a card), the "Ready to record" switch (on: green at 18%; off:
    /// the control fill) and "Draft" beside it (on: the drafts' purple at 18%): their labels read over any surface behind them.
    @Test func theSelectionBarAndTheReadySwitchReadOverTheScreen() {
        let bars: [(name: String, fill: Color, text: [Color])] = [
            ("selection bar", Palette.Page.selectionBar, [Palette.ink, Palette.aiText, Palette.aiTextStrong]),
            ("Ready to record switch, on", Palette.Page.readyFill, [Palette.successText]),
            ("Ready to record switch, off", Palette.fill, [Palette.ink]),
            ("Draft, on", Palette.Page.draftFill, [Palette.Scripts.draftText]), ("Draft, off", Palette.fill, [Palette.ink, Palette.ink2]),
        ]
        for appearance in Appearance.allCases {
            for bar in bars {
                for surface in surfaces {
                    for token in bar.text {
                        let value = ratio(token, onTint: bar.fill, over: surface.color, in: appearance)
                        #expect(value >= ColorContrast.textMinimum, "text on the \(bar.name) over \(surface.name), \(appearance): \(value)")
                    }
                }
            }
        }
    }

    /// The slider: the white thumb and the yellow fill stand out from the track and from every surface (3:1).
    /// The Settings icons (`SettingsIcon`) are seen on their tiles over the row's card (`surface`): each family's glyph on the top and the
    /// bottom of its tile's gradient, as a part of a control (1.4.11).
    @Test func theSettingsIconsStandOutOnTheirTiles() {
        let families: [(name: String, glyph: Color, top: Color, bottom: Color)] = [
            ("tool", Palette.Settings.toolGlyph, Palette.Settings.toolTileTop, Palette.Settings.toolTileBottom),
            ("ai", Palette.Settings.aiGlyph, Palette.Settings.aiTileTop, Palette.Settings.aiTileBottom),
            ("general", Palette.Settings.generalGlyph, Palette.Settings.generalTileTop, Palette.Settings.generalTileBottom),
            ("pro", Palette.Settings.proGlyph, Palette.Settings.proTileTop, Palette.Settings.proTileBottom),
        ]
        for appearance in Appearance.allCases {
            for family in families {
                for tile in [family.top, family.bottom] {
                    let measured = ratio(family.glyph, onTint: tile, over: Palette.surface, in: appearance)
                    #expect(measured >= ColorContrast.componentMinimum, "\(family.name) glyph on its tile, \(appearance): \(measured)")
                }
            }
        }
    }

    /// Settings › Remote: the numbers of the steps on the other device (`accText` on the yellow tint over the card), and CONNECTED and
    /// the waiting line over the night.
    @Test func theRemotePagesWordsRead() {
        for appearance in Appearance.allCases {
            let number = ratio(Palette.accText, onTint: Palette.Settings.toolTileTop, over: Palette.surface, in: appearance)
            #expect(number >= ColorContrast.textMinimum, "a step's number, \(appearance): \(number)")
            for token in [("successText", Palette.successText), ("accText", Palette.accText)] {
                let measured = ratio(token.1, on: Palette.bg, in: appearance)
                #expect(measured >= ColorContrast.textMinimum, "\(token.0) on the night, \(appearance): \(measured)")
            }
        }
    }

    @Test func theSliderPartsStandOutFromTheirSurface() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                let thumb = ratio(Palette.Slider.thumb, on: surface.color, in: appearance)
                #expect(thumb >= ColorContrast.componentMinimum, "thumb on \(surface.name)")
                let base = rgb(surface.color, in: appearance)
                let track = rgb(Palette.Slider.track, in: appearance, over: base)
                let fill = rgb(Palette.Slider.fill, in: appearance, over: track)
                #expect(ColorContrast.ratio(fill, track) >= ColorContrast.componentMinimum, "fill on the track over \(surface.name), \(appearance)")
                let thumbOnTrack = ColorContrast.ratio(rgb(Palette.Slider.thumb, in: appearance, over: track), track)
                #expect(thumbOnTrack >= ColorContrast.componentMinimum, "thumb on the track")
            }
        }
    }

    /// The first flight's quiet words (`Palette.Flight.quietInk`): its words on the night, at the strongest haze of a chapter (its
    /// violet light, the brightest of the washes, over the night), and a waiting yellow button's title on the yellow at 20%.
    @Test func theFirstFlightsQuietWordsRead() {
        for appearance in Appearance.allCases {
            let night = rgb(Palette.Flight.night, in: appearance)
            let haze = rgb(Palette.Universe.nightViolet.opacity(0.30), in: appearance, over: night)
            let waiting = rgb(Palette.acc.opacity(0.2), in: appearance, over: night)
            for (name, surface) in [("night", night), ("the haze", haze), ("the waiting button", waiting)] {
                let value = ColorContrast.ratio(rgb(Palette.Flight.quietInk, in: appearance, over: surface), surface)
                #expect(value >= ColorContrast.textMinimum, "quietInk on \(name), \(appearance): \(value)")
            }
        }
    }

    /// The "● REC" label, and the empty state's title and line, over the night.
    @Test func theRecPillAndTheEmptyStateRead() {
        for appearance in Appearance.allCases {
            for surface in surfaces {
                #expect(ratio(Palette.ink, on: surface.color, in: appearance) >= ColorContrast.textMinimum, "REC on \(surface.name)")
                #expect(ratio(Palette.ink2, on: surface.color, in: appearance) >= ColorContrast.textMinimum, "the empty state's line on \(surface.name)")
            }
            // The violet core of the ring sits behind the title at its strongest.
            let core = rgb(Palette.Scripts.emptyRingCore, in: appearance, over: rgb(Palette.bg, in: appearance))
            #expect(ColorContrast.ratio(rgb(Palette.ink, in: appearance, over: core), core) >= ColorContrast.textMinimum)
        }
    }

    /// Find inspiration: the featured card's words on its violet night and at its brightest point (the light of its top corner), the chosen
    /// topic chip (white words on violet; the chip apart from the sheet's night, 3:1, since it is what says which topic is chosen), the dock's
    /// lightbulb (an icon that informs, 3:1) and the empty Scripts' cards (their words and their icons on their tiles).
    @Test func findInspirationReadsOnItsCardItsChipsAndItsWaysIn() {
        for appearance in Appearance.allCases {
            let card = Palette.Scripts.inspirationCard
            for (name, token) in [("ink", Palette.ink), ("ink2", Palette.ink2), ("aiText", Palette.aiText)] {
                let flat = ratio(token, on: card, in: appearance)
                let lit = ratio(token, onTint: Palette.Scripts.inspirationCardGlow, over: card, in: appearance)
                #expect(flat >= ColorContrast.textMinimum, "\(name) on the inspiration card, \(appearance): \(flat)")
                #expect(lit >= ColorContrast.textMinimum, "\(name) under the card's light, \(appearance): \(lit)")
            }
            let chip = ratio(Palette.ink, on: Palette.Scripts.inspirationChipOn, in: appearance)
            #expect(chip >= ColorContrast.textMinimum, "the chosen chip's words, \(appearance): \(chip)")
            let chipEdge = ratio(Palette.Scripts.inspirationChipOn, on: Palette.sheetNight, in: appearance)
            #expect(chipEdge >= ColorContrast.componentMinimum, "the chosen chip on the sheet, \(appearance): \(chipEdge)")
            let bulb = ratio(Palette.accText, onTint: Palette.accSoft, over: Palette.Scripts.dockBase, in: appearance)
            #expect(bulb >= ColorContrast.componentMinimum, "the dock's lightbulb, \(appearance): \(bulb)")
            for surface in [Palette.surface, Palette.sheetNight] {
                #expect(ratio(Palette.ink, on: surface, in: appearance) >= ColorContrast.textMinimum, "a way in's title, \(appearance)")
                #expect(ratio(Palette.ink2, on: surface, in: appearance) >= ColorContrast.textMinimum, "a way in's line, \(appearance)")
            }
            let accentIcon = ratio(Palette.accText, onTint: Palette.accSoft, over: Palette.surface, in: appearance)
            #expect(accentIcon >= ColorContrast.componentMinimum, "Find inspiration's lightbulb on its tile, \(appearance): \(accentIcon)")
            #expect(ratio(Palette.ink, on: Palette.surface3, in: appearance) >= ColorContrast.componentMinimum, "the other icons, \(appearance)")
        }
    }

    // MARK: - The math

    /// Interstellar (Starry sky): the night under every browse screen is darker than `bg`, so every text token reads on it, and still reads at its
    /// brightest point: a wash light, a nebula's heart and the Milky Way band all on the same spot (the rule: the worst point, not the average).
    @Test func theInterstellarNightKeepsTheTextTokensReadableEvenAtItsBrightestPoint() {
        let washes: [(name: String, color: Color)] = [
            ("indigo", Palette.Sky.interstellarWashIndigo), ("magenta", Palette.Sky.interstellarWashMagenta), ("teal", Palette.Sky.interstellarWashTeal),
        ]
        let nebulae: [(name: String, hue: NebulaHue)] = [("blue", .blue), ("magenta", .magenta), ("teal", .teal)]
        let nebulaPeak = StarfieldMath.interstellarNebulaOpacity.upperBound
        let band = Palette.Sky.interstellarBand.opacity(StarfieldMath.bandPeakOpacity)
        let tokens: [(name: String, color: Color)] = [("ink", Palette.ink), ("ink2", Palette.ink2)]

        for appearance in Appearance.allCases {
            let base = rgb(Palette.Sky.interstellarBg, in: appearance)
            for token in textTokens {
                let value = ratio(token.color, on: Palette.Sky.interstellarBg, in: appearance)
                #expect(value >= ColorContrast.textMinimum, "\(token.name) on the interstellar night, \(appearance): \(value)")
            }
            for wash in washes {
                for nebula in nebulae {
                    let lit = rgb(wash.color, in: appearance, over: base)
                    let withNebula = rgb(nebula.hue.color.opacity(nebulaPeak), in: appearance, over: lit)
                    let brightest = rgb(band, in: appearance, over: withNebula)
                    for token in tokens {
                        let value = ColorContrast.ratio(rgb(token.color, in: appearance, over: brightest), brightest)
                        #expect(
                            value >= ColorContrast.textMinimum,
                            "\(token.name) on the \(wash.name) wash + \(nebula.name) nebula + band, \(appearance): \(value)"
                        )
                    }
                }
            }
        }
    }

    @Test func theRatioIsTheStandardOne() {
        let black = ColorContrast.RGB(red: 0, green: 0, blue: 0)
        let white = ColorContrast.RGB(red: 1, green: 1, blue: 1)
        #expect(abs(ColorContrast.ratio(black, white) - 21) < 0.001)
        #expect(abs(ColorContrast.ratio(white, white) - 1) < 0.001)
        // #767676 on white is the classic 4.54:1.
        let gray = ColorContrast.RGB(hex: 0x767676)
        #expect(abs(ColorContrast.ratio(gray, white) - 4.54) < 0.01)
        // Translucent white over black is the gray it looks like.
        let half = ColorContrast.composite(white, alpha: 0.5, over: black)
        #expect(abs(half.red - 0.5) < 0.001)
    }
}
