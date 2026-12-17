//
//  PrompterSettingsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("PrompterSettings")
struct PrompterSettingsTests {
    @Test func v1SettingsKeepFontSizeAndSpeed() throws {
        let v1 = """
        {"speed":1.4,"font":"legible","size":40,"lineSpacing":1.5,"alignment":"left","textColor":"#FFD60A",
         "margin":24,"dim":0.5,"showsGuide":true,"guidePosition":0.4,"isMirrored":false,"scrollMode":"voice",
         "studioBackground":"#1C1C1E","showsCues":false}
        """
        let settings = try JSONDecoder().decode(PrompterSettings.self, from: Data(v1.utf8))
        // Same pace on the new scale: 1.4 × 150 = 210 words a minute.
        #expect(settings.speed == 210.0 / 215)
        #expect(settings.font == .legible)
        #expect(settings.size == 40)
        #expect(settings.scrollMode == .voice)
        #expect(settings.showsCues, "off from the start then, on for everyone now")
        #expect(settings.margin == 24)
        // What they didn't save opens as today's first use; a line they never moved stays where Cue recommends.
        #expect(settings.backgroundOpacity == 0.43)
        #expect(settings.readingWidth == 0.68)
        #expect(settings.cameraBlur == 0)
        #expect(settings.textWindowHeight == 290)
        #expect(settings.readingLineOffset == nil)
        #expect(settings.customSafeZone == SafeZoneMargins())
    }

    @Test func startsAtTheNaturalSpeed() {
        #expect(PrompterSettings().speed == ReadTime.naturalSpeed)
    }

    /// The owner's first look on an iPhone (17/12/2026), exactly: 22 pt, lines 1.00 apart, a window 290 pt × 68% with 8-pt margins, the
    /// line 10% down the screen, a 43% shade, no blur; Studio's line 10% down its text.
    @Test func anIPhoneOpensWithTheOwnersFirstLook() {
        let first = PrompterSettings.firstUse(regularWidth: false)
        #expect(first.size == 22)
        #expect(first.lineSpacing == 1)
        #expect(first.textWindowHeight == 290)
        #expect(first.readingWidth == 0.68)
        #expect(first.margin == 8)
        #expect(first.backgroundOpacity == 0.43)
        #expect(first.cameraBlur == 0)
        #expect(first.guidePosition == 0.1)
        for (height, lensY) in [(874.0, 31.0), (852, 29.5), (667, 10), (956, 31)] {
            #expect(first.readingLine(on: ReadingLinePercent(screenHeight: height, lensY: lensY)) == 0.1, "\(height)")
        }
        // Saved settings that miss a key take today's first values; nothing else about them changes.
        let saved = try? JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"size":40,"margin":24}"#.utf8))
        #expect(saved?.size == 40 && saved?.margin == 24 && saved?.lineSpacing == 1 && saved?.backgroundOpacity == 0.43)
    }

    /// The first shade is the least that keeps white script text (large text: 3:1) readable over the brightest wall behind it, a white one:
    /// 40% gave 2.85:1 (measured on the recorder's capture over a white scene), 43% gives 3.14:1.
    @Test func whiteTextReadsOverAWhiteWall() {
        let white = ColorContrast.RGB(red: 1, green: 1, blue: 1)
        let black = ColorContrast.RGB(red: 0, green: 0, blue: 0)
        let shade = PrompterSettings.firstUse(regularWidth: false).backgroundOpacity
        let ratio = ColorContrast.ratio(white, ColorContrast.composite(black, alpha: shade, over: white))
        #expect(ratio >= 3, "\(ratio)")
        #expect(ColorContrast.ratio(white, ColorContrast.composite(black, alpha: shade - 0.02, over: white)) < 3.05, "no darker than it needs")
    }

    /// An iPad scales the iPhone's look by Studio's 1.35: about the same characters a line and lines in the window.
    @Test func anIPadOpensWithTheIPhonesLookScaledUp() {
        let phone = PrompterSettings.firstUse(regularWidth: false)
        let pad = PrompterSettings.firstUse(regularWidth: true)
        #expect(pad.size == 30)
        #expect(pad.textWindowHeight == 380)
        #expect(pad.readingWidth == 0.52)
        #expect(pad.margin == 40)
        #expect(pad.readingLineOffset == nil, "under, or beside, the lens")
        #expect(pad.lineSpacing == phone.lineSpacing && pad.backgroundOpacity == phone.backgroundOpacity && pad.cameraBlur == phone.cameraBlur)
        // Characters a line (half an em each) and lines in the window: iPhone 17 (402 pt) against an 11-inch iPad (834 pt).
        let phoneCharacters = (402 * phone.readingWidth - 2 * phone.margin) / (phone.size / 2)
        let padCharacters = (834 * pad.readingWidth - 2 * pad.margin) / (pad.size / 2)
        #expect(abs(phoneCharacters - padCharacters) < 1.5, "\(phoneCharacters) \(padCharacters)")
        #expect(abs(phone.textWindowHeight / phone.size - pad.textWindowHeight / pad.size) < 1)
        #expect(834 * pad.readingWidth >= PrompterSettings.minimumReadingWidthPoints)
        #expect(pad.size * PrompterSettings.studioScale <= PrompterSettings.regularWidthMaximumSize)
    }

    @Test func startsWithTheOriginalWindowAndTheCoachOn() {
        let settings = PrompterSettings()
        #expect(settings.readingWidth == PrompterSettings.defaultReadingWidth)
        #expect(settings.textWindowHeight == PrompterSettings.defaultTextWindowHeight)
        #expect(PrompterSettings.readingWidthRange.contains(settings.readingWidth))
        #expect(PrompterSettings.textWindowHeightRange.contains(settings.textWindowHeight))
        #expect(settings.showsCues)
    }

    @Test func settingsSavedBeforeTheRigsAndSafeZoneRowsDecodeWithThemOff() throws {
        let settings = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"size":36,"isMirrored":true}"#.utf8))
        #expect(settings.isMirrored)
        #expect(!settings.isFlippedVertically)
        #expect(settings.safeZoneKey == nil)
    }

    @Test func flipAndTheSafeZoneChoiceAreSaved() throws {
        var settings = PrompterSettings()
        settings.isFlippedVertically = true
        settings.safeZoneKey = SafeZoneChoice.custom.key
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.isFlippedVertically)
        #expect(decoded.safeZoneKey == "custom")
    }

    /// New York keeps the raw value "serif" the serif choice was saved with.
    @Test func theSerifChoiceOfBeforeIsNewYork() throws {
        let settings = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"font":"serif"}"#.utf8))
        #expect(settings.font == .newYork)
        #expect(PrompterFont.allCases.map(\.label) == ["SF Pro", "New York", "SF Rounded", "Lexend", "Atkinson Hyperlegible"])
    }

    // 1.0× meant 150 words a minute before the scale changed; the pace is kept on the 5 wpm step nearest it, held to 2× (300).
    @Test(arguments: [(1.0, 150.0 / 215), (0.5, 75.0 / 215), (2.0, 300.0 / 215), (6.0, 300.0 / 215)] as [(Double, Double)])
    func speedsSavedBeforeTheNewScaleKeepTheirPace(_ saved: Double, _ expected: Double) throws {
        let settings = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"speed":\#(saved)}"#.utf8))
        #expect(settings.speed == expected)
    }

    @Test func speedsSavedOnTheNewScaleStayPut() throws {
        var settings = PrompterSettings()
        settings.speed = 1.3
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.speed == 1.3)
    }

    @Test func clampedSpeedStepsInFiveWordsAMinuteWithinTheRange() {
        // 0.74× is 159 words a minute: the step of 5 nearest is 160.
        #expect(PrompterSettings.clampedSpeed(0.74) == 160 / ReadTime.wordsPerMinuteAtOneX)
        #expect(PrompterSettings.clampedSpeed(0.1) == 30 / ReadTime.wordsPerMinuteAtOneX)
        #expect(PrompterSettings.clampedSpeed(4) == 300 / ReadTime.wordsPerMinuteAtOneX)
    }

    /// The range is the speed scale's ends, 0.2× and 2×: 30 and 300 words a minute.
    @Test func theSpeedRangeIsTheScalesEnds() {
        #expect(PrompterSettings.speedRange.lowerBound == SpeedScale.speed(forMultiple: 0.2))
        #expect(PrompterSettings.speedRange.upperBound == SpeedScale.speed(forMultiple: 2))
        #expect(ReadTime.wordsPerMinute(speed: PrompterSettings.speedRange.lowerBound).rounded() == 30)
        #expect(ReadTime.wordsPerMinute(speed: PrompterSettings.speedRange.upperBound).rounded() == 300)
    }

    /// The 3×, 4× and 5× the slider had before 20/10/2026 open on 2×; a speed inside the range opens as it was saved.
    @Test(arguments: [(3.0, 2.0), (4.0, 2.0), (5.0, 2.0), (2.0, 2.0), (1.5, 1.5), (0.5, 0.5)] as [(Double, Double)])
    func speedsSavedPastTheFastestStopOpenOnIt(_ savedMultiple: Double, _ expectedMultiple: Double) throws {
        let saved = Data(#"{"speed":\#(savedMultiple * 150 / 215),"speedCalibration":215}"#.utf8)
        let settings = try JSONDecoder().decode(PrompterSettings.self, from: saved)
        #expect(abs(SpeedScale.multiple(forSpeed: settings.speed) - expectedMultiple) < 0.000_001)
        #expect(settings.speedLabel == SpeedScale.label(forMultiple: expectedMultiple))
    }

    /// Sizes are held to 12…80 points (80 is Studio's biggest on an iPad): anything saved outside opens on the nearest end, and the
    /// small sizes are kept.
    @Test(arguments: [(12.0, 12.0), (14.0, 14.0), (8.0, 12.0), (80.0, 80.0), (120.0, 80.0), (36.0, 36.0)] as [(Double, Double)])
    func sizesOpenInsideTheRange(_ saved: Double, _ expected: Double) throws {
        let settings = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"size":\#(saved)}"#.utf8))
        #expect(settings.size == expected)
    }

    @Test func marginsAboveWhatAScreenAllowsAreClamped() throws {
        // An iPad's Studio may set up to 30% of the width a side; nothing wider is read back.
        let wide = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"margin":200}"#.utf8))
        #expect(wide.margin == 200)
        let tooWide = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"margin":900}"#.utf8))
        #expect(tooWide.margin == 600)
    }

    /// Studio's iPad sizes never reach the Selfie window: it draws at most 56 pt text and 40 pt margins.
    @Test func theSelfieWindowHoldsStudiosIPadSizes() {
        var settings = PrompterSettings()
        settings.size = 80
        settings.margin = 300
        #expect(settings.heldToSelfie.size == 56)
        #expect(settings.heldToSelfie.margin == 40)
        settings.size = 30
        settings.margin = 20
        #expect(settings.heldToSelfie == settings)
    }

    /// On an iPhone the ranges are the table's; on a wide screen the window may be 360 pt, Studio's text 80 pt and its margins 30% a side.
    @Test func rangesFollowTheScreen() {
        #expect(PrompterSettings.readingWidthRange(screenWidth: 402) == PrompterSettings.readingWidthRange)
        #expect(PrompterSettings.readingWidthRange(screenWidth: 0) == PrompterSettings.readingWidthRange)
        let iPad = PrompterSettings.readingWidthRange(screenWidth: 1032)
        #expect(abs(iPad.lowerBound - 360.0 / 1032) < 0.0001 && iPad.upperBound == 0.93)
        #expect(PrompterSettings.sizeRange(regularWidth: false) == PrompterSettings.sizeRange)
        #expect(PrompterSettings.sizeRange(regularWidth: true) == 12...80)
        #expect(PrompterSettings.marginRange(screenWidth: 1032, regularWidth: false) == PrompterSettings.marginRange)
        #expect(PrompterSettings.marginRange(screenWidth: 1032, regularWidth: true) == 8...308)
        #expect(PrompterSettings.marginRange(screenWidth: 100, regularWidth: true) == PrompterSettings.marginRange)
    }

    @Test func roundTrips() throws {
        var settings = PrompterSettings()
        settings.readingWidth = 0.7
        settings.cameraBlur = 9
        settings.textWindowHeight = 320
        settings.readingLineOffset = 140
        settings.customSafeZone.bottom = 30
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
    }

    // MARK: - Voice Following for everyone (31/10/2026)

    @Test func aSteadySavedByAnOlderBuildOpensOnVoiceFollowing() throws {
        let old = Data(#"{"size":40,"scrollMode":"steady"}"#.utf8)
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: old)
        #expect(decoded.scrollMode == .voice)
        #expect(decoded.size == 40, "only the mode moves")
    }

    @Test func aSteadyPickedFromNowOnStays() throws {
        var picked = PrompterSettings()
        picked.scrollMode = .steady
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: JSONEncoder().encode(picked))
        #expect(decoded.scrollMode == .steady)
    }

    @Test func settingsMovedToVoiceFollowingAreWrittenWithTodaysRevision() throws {
        let moved = try JSONDecoder().decode(PrompterSettings.self, from: Data(#"{"scrollMode":"steady"}"#.utf8))
        let rewritten = try #require(String(data: JSONEncoder().encode(moved), encoding: .utf8))
        #expect(rewritten.contains(#""scrollModeRevision":\#(PrompterSettings.voiceForEveryoneRevision)"#))
        #expect(try JSONDecoder().decode(PrompterSettings.self, from: Data(rewritten.utf8)).scrollMode == .voice)
    }

    // MARK: - AI Coach for everyone (16/12/2026)

    /// Off was how every install started: it isn't a choice anyone made.
    @Test func aCoachOffSavedByAnOlderBuildOpensOn() throws {
        let old = Data(#"{"size":40,"scrollMode":"steady","scrollModeRevision":1,"showsCues":false}"#.utf8)
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: old)
        #expect(decoded.showsCues)
        #expect(decoded.size == 40 && decoded.scrollMode == .steady, "only the coach moves")
        let rewritten = try JSONDecoder().decode(PrompterSettings.self, from: JSONEncoder().encode(decoded))
        #expect(rewritten.showsCues)
    }

    @Test func aCoachTurnedOffFromNowOnStaysOff() throws {
        var off = PrompterSettings()
        off.showsCues = false
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: JSONEncoder().encode(off))
        #expect(!decoded.showsCues)
    }

    /// "Hide controls while recording" is gone: settings saved while it existed still load, with
    /// everything else kept, and the old key is not written back.
    @Test func settingsSavedWithTheRemovedHideControlsKeyStillLoad() throws {
        let saved = Data(#"{"size":40,"readingWidth":0.7,"hidesControlsWhileRecording":true}"#.utf8)
        let decoded = try JSONDecoder().decode(PrompterSettings.self, from: saved)
        #expect(decoded.size == 40)
        #expect(decoded.readingWidth == 0.7)
        let rewritten = try #require(String(data: JSONEncoder().encode(decoded), encoding: .utf8))
        #expect(!rewritten.contains("hidesControlsWhileRecording"))
    }

    @Test(arguments: [(0.0, "Off"), (4.0, "Subtle"), (10.0, "Soft"), (20.0, "Medium")])
    func cameraBlurHasFourGentleLevels(_ amount: Double, _ label: String) {
        var settings = PrompterSettings()
        settings.cameraBlur = amount
        #expect(settings.cameraBlurLabel == label)
        #expect(CameraBlurLevel(amount: amount).strength < 1)
    }
}
