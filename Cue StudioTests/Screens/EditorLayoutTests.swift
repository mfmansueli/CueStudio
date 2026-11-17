//
//  EditorLayoutTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Testing
@testable import Cue_Studio

@Suite("EditorLayout")
struct EditorLayoutTests {
    /// Usable heights (screen minus the real safe areas and the 44 pt navigation bar) of the screens the editor is checked on.
    private enum Screen: CGFloat, CaseIterable {
        case iPhoneSE = 603
        case iPhoneMini = 684
        case iPhone16 = 715
        case iPhone16Pro = 734
        case iPhone16ProMax = 816
    }

    private let sizes: [EditorPanelSize] = [.mini, .medium, .full]

    // MARK: - Classes

    @Test func classesFollowTheUsableHeight() {
        #expect(EditorHeightClass(usableHeight: Screen.iPhoneSE.rawValue) == .veryCompact)
        #expect(EditorHeightClass(usableHeight: Screen.iPhoneMini.rawValue) == .compact)
        #expect(EditorHeightClass(usableHeight: Screen.iPhone16.rawValue) == .regular)
        #expect(EditorHeightClass(usableHeight: Screen.iPhone16Pro.rawValue) == .regular)
        #expect(EditorHeightClass(usableHeight: Screen.iPhone16ProMax.rawValue) == .regular)
    }

    @Test func largeTextMakesARegularScreenCompact() {
        #expect(EditorHeightClass(usableHeight: Screen.iPhone16.rawValue, largeText: true) == .compact)
        #expect(EditorHeightClass(usableHeight: Screen.iPhoneSE.rawValue, largeText: true) == .veryCompact)
    }

    @Test func theSmallestScreensGetShorterBarsAndIconOnlyToolbars() {
        let se = EditorLayout(usableHeight: Screen.iPhoneSE.rawValue)
        #expect(se.playerBar == 40)
        #expect(se.heightClass.toolbarLabelSize == 11, "the SE shows every tool's name too")
        #expect(se.heightClass.mainTrackHeight == 44)
        #expect(se.heightClass.laneHeight == 36)
        let mini = EditorLayout(usableHeight: Screen.iPhoneMini.rawValue)
        #expect(mini.heightClass.mainTrackHeight == 48)
        #expect(mini.heightClass.laneHeight == 40)
        #expect(mini.heightClass.toolbarLabelSize == 11, "never smaller")
        let pro = EditorLayout(usableHeight: Screen.iPhone16Pro.rawValue)
        #expect(pro.heightClass.mainTrackHeight == 56)
        #expect(pro.heightClass.laneHeight == 44)
        // Under a panel a track is as tall as the video track there.
        #expect(pro.heightClass.panelLaneHeight == 40)
        #expect(se.heightClass.panelLaneHeight == 36)
        #expect(pro.heightClass.toolbarLabelSize == 11)
    }

    // MARK: - Nothing open

    /// Every track out (a new edit's by default), the video keeps at least half: the timeline takes what the tracks need, up to
    /// what's left under the video; on a tall window the tracks are as tall as a track alone and the video gets the rest.
    @Test func withNothingOpenTheVideoKeepsAtLeastHalf() {
        for screen in Screen.allCases {
            let layout = EditorLayout(usableHeight: screen.rawValue)
            #expect(layout.preview >= screen.rawValue / 2 - 0.01, "\(screen)")
            #expect(layout.toolbar == 64)
            #expect(layout.panel == 0)
            #expect(abs(layout.preview + layout.playerBar + layout.timeline + layout.toolbar - screen.rawValue) < 0.5, "\(screen)")
            #expect(layout.preview >= EditorLayout.previewMinimum(for: screen.rawValue), "\(screen)")
        }
        // The ruler, the video track and four 44 pt tracks, each with the 6 pt under it.
        #expect(EditorLayout(usableHeight: 900).timeline == 290)
        #expect(EditorLayout(usableHeight: 1_200).timeline == 290)
        #expect(EditorLayout(usableHeight: 1_200).openLaneHeight == 44)
    }

    // MARK: - Panels

    @Test func thePreviewNeverGoesBelowItsMinimum() {
        for screen in Screen.allCases {
            for size in sizes {
                for focus in [false, true] {
                    let layout = EditorLayout(usableHeight: screen.rawValue, panel: size, panelFocusesLane: focus)
                    #expect(layout.preview >= EditorLayout.previewMinimum(for: screen.rawValue) - 0.01, "\(screen) \(size)")
                    #expect(layout.toolbar == 0)
                }
            }
        }
    }

    @Test func anInlinePanelFillsTheHeightExactly() {
        for screen in Screen.allCases {
            for size in sizes {
                let layout = EditorLayout(usableHeight: screen.rawValue, panel: size)
                guard layout.panelPresentation == .inline else { continue }
                #expect(layout.panel > 0)
                #expect(abs(layout.preview + layout.playerBar + layout.timeline + layout.panel - screen.rawValue) < 0.5, "\(screen) \(size)")
            }
        }
    }

    @Test func panelsHaveTheirSizesOnTheDesignScreen() {
        let usable = Screen.iPhone16Pro.rawValue
        #expect(EditorLayout(usableHeight: usable, panel: .mini).panel == EditorPanelSize.clamp(0.27 * usable, 200, 250))
        #expect(EditorLayout(usableHeight: usable, panel: .medium).panel == 0.38 * usable)
        #expect(EditorLayout(usableHeight: usable, panel: .full).panel == 0.5 * usable)
        #expect(EditorPanelSize.mini.height(for: 2_000) == 250)
        #expect(EditorPanelSize.medium.height(for: 400) == 250)
        #expect(EditorPanelSize.full.height(for: 2_000) == 420)
        #expect(EditorPanelSize.full.height(for: 400) == 330)
    }

    // MARK: - Expanded styling panels

    @Test func anExpandedStylingPanelLeavesOnlyTheSmallestPreview() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue
            let standard = EditorLayout(usableHeight: usable, panel: .full)
            let expanded = EditorLayout(usableHeight: usable, panel: .full, panelIsExpanded: true)
            #expect(expanded.panelPresentation == .inline, "\(screen)")
            #expect(abs(expanded.preview - EditorLayout.previewMinimum(for: usable)) < 0.01, "\(screen)")
            #expect(expanded.panel > standard.panel + 60, "\(screen)")
            #expect(expanded.preview < standard.preview, "\(screen)")
            #expect(!expanded.panelIsCompressed, "\(screen)")
            #expect(abs(expanded.preview + expanded.playerBar + expanded.timeline + expanded.panel - usable) < 0.5, "\(screen)")
        }
    }

    /// Which panels expand is the panel's (`EditorPanel.isExpandable`: the styling panels and Clean up, whose Text tab needs the
    /// room); the layout gives an expanded one, whatever its size, all but the smallest preview, and no panel is no expansion.
    @Test @MainActor func onlyExpandablePanelsExpand() {
        let usable = Screen.iPhone16Pro.rawValue
        let expandable = EditorPanel.allCases.filter(\.isExpandable)
        #expect(expandable.contains(.pauses) && expandable.contains(.textStyle) && expandable.contains(.captionStyle))
        #expect(expandable.allSatisfy { $0.size == .full || $0 == .pauses })
        let medium = EditorLayout(usableHeight: usable, panel: .medium, panelIsExpanded: true)
        #expect(abs(medium.preview - EditorLayout.previewMinimum(for: usable)) < 0.01)
        #expect(medium.panel > EditorLayout(usableHeight: usable, panel: .medium).panel)
        #expect(EditorLayout(usableHeight: usable, panelIsExpanded: true) == EditorLayout(usableHeight: usable))
    }

    /// The standard styling panel gives its controls more room than it did (44%, 300–380 pt), and the
    /// video still shows large.
    @Test func theStandardStylingPanelIsHalfTheHeight() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let layout = EditorLayout(usableHeight: screen.rawValue, panel: .full)
            #expect(layout.panel >= 330, "\(screen)")
            #expect(layout.preview >= 0.4 * screen.rawValue, "\(screen)")
        }
    }

    /// Canvas 2 R10 §7.3: Text style and Caption style keep the ruler and their own track above them, the video at least its
    /// smallest and the panel at least a whole row of styles; expanded or typing, the timeline may go.
    @Test func aFullPanelKeepsTheRulerAndItsTrackAboveIt() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue
            let layout = EditorLayout(usableHeight: usable, panel: .full, panelFocusesLane: true)
            let heightClass = EditorHeightClass(usableHeight: usable)
            #expect(layout.timeline >= heightClass.rulerHeight + heightClass.panelLaneHeight, "\(screen)")
            #expect(layout.showsTimeline, "\(screen)")
            #expect(layout.panel >= EditorPanelSize.fullMinimum, "\(screen)")
            #expect(layout.preview >= EditorLayout.previewMinimum(for: usable) - 0.01, "\(screen)")
            #expect(abs(layout.preview + layout.playerBar + layout.timeline + layout.panel - usable) < 0.5, "\(screen)")
            #expect(EditorLayout(usableHeight: usable, panel: .full, panelFocusesLane: true, panelIsExpanded: true).timeline == 0)
        }
    }

    @Test func withTheKeyboardUpAnExpandedPanelSharesTheHeightLikeAnyOther() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue - keyboard
            let expanded = EditorLayout(usableHeight: usable, stableHeight: screen.rawValue, panel: .full, panelIsExpanded: true)
            #expect(expanded.preview >= EditorLayout.previewMinimumWithKeyboard(for: usable) - 0.01, "\(screen)")
            #expect(abs(expanded.preview + expanded.playerBar + expanded.timeline + expanded.panel - usable) < 0.5, "\(screen)")
        }
    }

    @Test func onTheSEExpandingIsTheSheetsTallerHeight() {
        let usable = Screen.iPhoneSE.rawValue
        let expanded = EditorLayout(usableHeight: usable, panel: .full, panelIsExpanded: true)
        #expect(expanded.panelPresentation == EditorLayout(usableHeight: usable, panel: .full).panelPresentation)
        guard case .sheet(let medium, let large) = expanded.panelPresentation else {
            Issue.record("Expected a sheet")
            return
        }
        #expect(medium < large)
    }

    @Test func onABigScreenAPanelTakesItsRoomFromTheTimeline() {
        let usable = Screen.iPhone16ProMax.rawValue
        let resting = EditorLayout(usableHeight: usable)
        let mini = EditorLayout(usableHeight: usable, panel: .mini)
        #expect(mini.preview == resting.preview)
        #expect(mini.timeline < resting.timeline)
    }

    /// The prompt's acceptance check: on the SE with Pauses open, the preview, the video track with
    /// the pauses and the panel's button all show without scrolling.
    @Test func onTheSEPausesKeepsTheVideoTrackInView() {
        let layout = EditorLayout(usableHeight: Screen.iPhoneSE.rawValue, panel: .medium)
        #expect(layout.panelPresentation == .inline)
        #expect(!layout.panelIsCompressed)
        #expect(layout.panel == 250)
        #expect(layout.timeline >= layout.heightClass.rulerHeight + layout.heightClass.panelMainTrackHeight)
        #expect(layout.showsTimeline)
        #expect(layout.preview >= 194)
    }

    /// With large text a mini or medium panel grows (by half at most) and the video gives the room, down to its minimum; the
    /// ruler and the video track stay. A styling panel keeps its size (it has its own expand).
    @Test func largeTextGivesMiniAndMediumPanelsMoreRoom() {
        for screen in Screen.allCases {
            let usable = screen.rawValue
            for size in [EditorPanelSize.mini, .medium] {
                let standard = EditorLayout(usableHeight: usable, panel: size)
                let large = EditorLayout(usableHeight: usable, panel: size, largeText: true)
                #expect(large.panelPresentation == .inline, "\(screen) \(size)")
                #expect(large.panel > standard.panel + 40, "\(screen) \(size)")
                #expect(large.panel <= size.height(for: usable) * EditorLayout.largeTextPanelGrowth + 0.01, "\(screen) \(size)")
                #expect(large.preview >= EditorLayout.previewMinimum(for: usable) - 0.01, "\(screen) \(size)")
                #expect(large.showsTimeline, "\(screen) \(size)")
                #expect(abs(large.preview + large.playerBar + large.timeline + large.panel - usable) < 0.5, "\(screen) \(size)")
            }
        }
        let usable = Screen.iPhone16Pro.rawValue
        #expect(EditorLayout(usableHeight: usable, panel: .full, largeText: true).panel == EditorLayout(usableHeight: usable, panel: .full).panel)
    }

    @Test func aPanelAboutATrackKeepsThatTrackInView() {
        for screen in Screen.allCases {
            let layout = EditorLayout(usableHeight: screen.rawValue, panel: .medium, panelFocusesLane: true)
            let needed = layout.heightClass.rulerHeight + layout.heightClass.panelMainTrackHeight
                + EditorLayout.laneGap + layout.heightClass.panelLaneHeight
            #expect(layout.timeline >= needed, "\(screen)")
        }
    }

    @Test func fullPanelsMayHideTheTimeline() {
        let layout = EditorLayout(usableHeight: Screen.iPhone16.rawValue, panel: .full)
        #expect(layout.panelPresentation == .inline)
        #expect(layout.timeline < 60)
        #expect(layout.preview >= EditorLayout.previewMinimum(for: Screen.iPhone16.rawValue))
    }

    @Test func onTheSEFullPanelsOpenAsASheetUnderThePreview() {
        let usable = Screen.iPhoneSE.rawValue
        let layout = EditorLayout(usableHeight: usable, panel: .full)
        guard case .sheet(let medium, let large) = layout.panelPresentation else {
            Issue.record("Expected a sheet")
            return
        }
        #expect(layout.preview == EditorLayout.previewMinimum(for: usable))
        #expect(abs(layout.preview + large - usable) < 0.5)
        #expect(medium <= large)
        #expect(layout.panel == 0)
    }

    @Test func aPanelTooTallForTheScreenGivesWayAndScrolls() {
        let layout = EditorLayout(usableHeight: 560, panel: .full)
        #expect(layout.preview >= EditorLayout.previewMinimum(for: 560))
        let tight = EditorLayout(usableHeight: 600, panel: .medium, panelFocusesLane: true)
        #expect(tight.preview >= EditorLayout.previewMinimum(for: 600) - 0.01)
        #expect(abs(tight.preview + tight.playerBar + tight.timeline + tight.panel - 600) < 0.5)
    }

    // MARK: - Keyboard

    /// What a software keyboard takes from the usable height (about 336 pt, less the bottom safe area
    /// the usable height already leaves out).
    private let keyboard: CGFloat = 302

    /// Opening the keyboard in a panel's field must not change what kind of screen this is, or how the
    /// panel is shown: that was what turned it into a sheet and closed it.
    @Test func theKeyboardNeverChangesTheClassOrTurnsAPanelIntoASheet() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            for size in sizes {
                let still = EditorLayout(usableHeight: screen.rawValue, panel: size)
                let typing = EditorLayout(usableHeight: screen.rawValue - keyboard, stableHeight: screen.rawValue, panel: size)
                #expect(typing.heightClass == still.heightClass, "\(screen) \(size)")
                #expect(typing.panelPresentation == .inline, "\(screen) \(size)")
                #expect(typing.playerBar == still.playerBar, "\(screen) \(size)")
                #expect(typing.keyboardIsUp)
            }
        }
    }

    /// Typing a text's words: Text style shows only its header, field and tabs, so the video keeps the rest, more than it had
    /// with the whole panel over the keyboard.
    @Test func typingATextLeavesTheVideoTheRoomThePanelDoesNotNeed() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue - keyboard
            let whole = EditorLayout(usableHeight: usable, stableHeight: screen.rawValue, panel: .full)
            let typing = EditorLayout(usableHeight: usable, stableHeight: screen.rawValue, panel: .full, typesInHeaderField: true)
            #expect(typing.panel <= EditorLayout.typingPanelHeight, "\(screen)")
            #expect(typing.preview > whole.preview, "\(screen)")
            #expect(abs(typing.preview + typing.playerBar + typing.timeline + typing.panel - usable) < 0.5, "\(screen)")
        }
    }

    @Test func withTheKeyboardUpTheHeightIsSharedWithoutOverlapAndKeepsTheFieldRoom() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue - keyboard
            for size in sizes {
                let layout = EditorLayout(usableHeight: usable, stableHeight: screen.rawValue, panel: size, panelFocusesLane: true)
                let total = layout.preview + layout.playerBar + layout.timeline + layout.panel
                #expect(abs(total - usable) < 0.5, "\(screen) \(size)")
                #expect(layout.timeline == 0 && layout.toolbar == 0, "\(screen) \(size)")
                // The video still shows the text being typed, and the panel has room for its header and its field.
                #expect(layout.preview >= EditorLayout.previewMinimumWithKeyboard(for: usable) - 0.01, "\(screen) \(size)")
                #expect(layout.panel >= min(EditorPanelSize.mini.height(for: usable), 150), "\(screen) \(size)")
            }
        }
    }

    @Test func aFullPanelGetsRoomForItsFieldAndTabsOverTheKeyboardOnEveryInlineScreen() {
        for screen in Screen.allCases where screen != .iPhoneSE {
            let layout = EditorLayout(usableHeight: screen.rawValue - keyboard, stableHeight: screen.rawValue, panel: .full)
            // Header 56 + the field 54 + the tabs 44 is the least (the scope scrolls under them).
            #expect(layout.panel >= 154, "\(screen)")
        }
    }

    @Test func onTheSEASheetPanelStaysExactlyAsItWasWhenTheKeyboardComesUp() {
        let se = Screen.iPhoneSE.rawValue
        let still = EditorLayout(usableHeight: se, panel: .full)
        let typing = EditorLayout(usableHeight: se - keyboard, stableHeight: se, panel: .full)
        #expect(typing.panelPresentation == still.panelPresentation)
        #expect(typing.preview == still.preview && typing.timeline == still.timeline)
        guard case .sheet = typing.panelPresentation else {
            Issue.record("Expected a sheet")
            return
        }
    }

    @Test func aSmallInsetIsNotAKeyboard() {
        let usable = Screen.iPhone16.rawValue
        let bar = EditorLayout(usableHeight: usable - 55, stableHeight: usable, panel: .full)
        #expect(!bar.keyboardIsUp)
        #expect(!EditorLayout(usableHeight: usable, panel: .full).keyboardIsUp)
    }

    @Test func closingTheKeyboardGivesTheSameLayoutBack() {
        let usable = Screen.iPhone16Pro.rawValue
        let before = EditorLayout(usableHeight: usable, stableHeight: usable, panel: .full)
        let after = EditorLayout(usableHeight: usable, panel: .full)
        #expect(before == after)
    }

    // MARK: - A header on two rows

    /// Owner 17/11/2026: a panel whose title went under its buttons (Spanish «Estilo de subtítulos» once Restablecer joins them) is
    /// taller by that row, so its content keeps the room its size gives it; the video gives the room, never below its smallest.
    @Test func aHeaderOnTwoRowsMakesThePanelTallerByThatRow() {
        let growth: CGFloat = 37
        for screen in [Screen.iPhone16, .iPhone16Pro, .iPhone16ProMax] {
            let usable = screen.rawValue
            for size in sizes {
                let one = EditorLayout(usableHeight: usable, panel: size)
                let two = EditorLayout(usableHeight: usable, panel: size, panelHeaderGrowth: growth)
                #expect(abs(two.panel - (one.panel + growth)) < 0.01, "\(screen) \(size)")
                #expect(abs(two.preview + two.playerBar + two.timeline + two.panel - usable) < 0.5, "\(screen) \(size)")
                #expect(two.preview >= EditorLayout.previewMinimum(for: usable) - 0.01, "\(screen) \(size)")
            }
        }
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue
            let one = EditorLayout(usableHeight: usable, panel: .full, panelFocusesLane: true)
            let two = EditorLayout(usableHeight: usable, panel: .full, panelFocusesLane: true, panelHeaderGrowth: growth)
            #expect(two.panel > one.panel, "\(screen)")
            #expect(two.panel >= EditorPanelSize.fullMinimum + growth, "\(screen)")
            #expect(abs(two.preview + two.playerBar + two.timeline + two.panel - usable) < 0.5, "\(screen)")
            #expect(EditorLayout(usableHeight: usable, panel: .full, panelHeaderGrowth: 0) == EditorLayout(usableHeight: usable, panel: .full))
        }
    }

    /// The header's row counts on the SE's sheet (its first height) and over the keyboard (the field keeps its room under it).
    @Test func aHeaderOnTwoRowsCountsInTheSheetAndOverTheKeyboard() {
        let growth: CGFloat = 37
        let usableSE = Screen.iPhoneSE.rawValue
        guard case .sheet(let medium, let large) = EditorLayout(usableHeight: usableSE, panel: .full).panelPresentation,
              case .sheet(let grown, let grownLarge) = EditorLayout(usableHeight: usableSE, panel: .full, panelHeaderGrowth: growth)
                  .panelPresentation else {
            Issue.record("Expected sheets on the SE")
            return
        }
        #expect(abs(grown - min(medium + growth, large)) < 0.01)
        #expect(grownLarge == large)
        for screen in Screen.allCases where screen != .iPhoneSE {
            let usable = screen.rawValue - keyboard
            let typing = EditorLayout(
                usableHeight: usable, stableHeight: screen.rawValue, panel: .full, typesInHeaderField: true, panelHeaderGrowth: growth
            )
            #expect(typing.panel <= EditorLayout.typingPanelHeight + growth, "\(screen)")
            #expect(abs(typing.preview + typing.playerBar + typing.timeline + typing.panel - usable) < 0.5, "\(screen)")
        }
    }
}
