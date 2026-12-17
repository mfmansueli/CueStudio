//
//  PrompterLookSeed.swift
//  Cue Studio
//

#if DEBUG
import Foundation

/// The prompter's look a UI test starts with (`-uiTestPrompterLook <smallest|largest|firstUse>`): the ends of every slider the text has, or the
/// look a creator gets on first use (22 pt, lines 1.00, a box 290 pt tall and 68% wide, margins 8, the line at 10% of the screen, the box 40%
/// dark). The prompter has to stay responsive at each.
nonisolated enum PrompterLookSeed: String {
    case smallest, largest, firstUse

    func apply(to settings: inout PrompterSettings) {
        switch self {
        case .smallest:
            settings.size = PrompterSettings.sizeRange.lowerBound
            settings.lineSpacing = PrompterSettings.lineSpacingRange.lowerBound
            settings.margin = PrompterSettings.marginRange.upperBound
            settings.readingWidth = PrompterSettings.readingWidthRange.lowerBound
            settings.textWindowHeight = PrompterSettings.textWindowHeightRange.lowerBound
            settings.backgroundOpacity = 0
            settings.guidePosition = PrompterSettings.guideRange.lowerBound
        case .largest:
            settings.size = PrompterSettings.sizeRange.upperBound
            settings.lineSpacing = PrompterSettings.lineSpacingRange.upperBound
            settings.margin = PrompterSettings.marginRange.lowerBound
            settings.readingWidth = PrompterSettings.readingWidthRange.upperBound
            settings.textWindowHeight = PrompterSettings.textWindowHeightRange.upperBound
            // Past the middle of any screen: the layout holds it to the lowest place the line can go.
            settings.readingLineOffset = 600
            settings.backgroundOpacity = 1
            settings.cameraBlur = PrompterSettings.cameraBlurRange.upperBound
            settings.guidePosition = PrompterSettings.guideRange.upperBound
        case .firstUse:
            settings.size = 22
            settings.lineSpacing = 1
            settings.textWindowHeight = 290
            settings.readingWidth = 0.68
            settings.margin = 8
            // 10% of an iPhone's height under its status bar's middle (about 87 pt on 874).
            settings.readingLineOffset = 56
            settings.backgroundOpacity = 0.4
        }
    }
}
#endif
