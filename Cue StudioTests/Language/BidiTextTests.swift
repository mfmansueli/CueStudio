//
//  BidiTextTests.swift
//  Cue StudioTests
//

import CoreText
import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// Pieces that read left to right by themselves keep the line's own order in a language read right to left (`BidiText`),
/// measured where Core Text draws them on one line: « تم التصدير · 1080P · 9:16 » met 9:16 first, and a recorded script's
/// "×3 ›" pointed right in Arabic (the Arabic store pictures, 20/11).
@Suite("Right to left: pieces keep the line's order")
struct BidiTextTests {
    /// How far from the line's left edge each of `pieces` starts in `text`, drawn on one line; `base` forces the paragraph's
    /// direction (nil: the text's own, from its first letter).
    private func offsets(of pieces: [String], in text: String, base: CTWritingDirection? = nil) -> [CGFloat] {
        var attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 17)]
        if var direction = base {
            let style = withUnsafeBytes(of: &direction) { raw in
                var setting = CTParagraphStyleSetting(
                    spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: raw.baseAddress!
                )
                return CTParagraphStyleCreate(&setting, 1)
            }
            attributes[NSAttributedString.Key(kCTParagraphStyleAttributeName as String)] = style
        }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        return pieces.map { piece in
            let index = (text as NSString).range(of: piece).location
            return CTLineGetOffsetForStringIndex(line, index, nil)
        }
    }

    @Test func anArabicLineMeetsTheResolutionBeforeTheRatio() {
        let format = BidiText.list(["1080P", "9:16"], rightToLeft: true)
        let arabic = offsets(of: ["1080P", "9:16"], in: "تم التصدير · \(format)")
        #expect(arabic[0] > arabic[1], "read from the right: 1080P, then 9:16 (\(arabic))")
        // Without the isolates, the two pieces were one run read from the left: the reverse of English.
        let glued = offsets(of: ["1080P", "9:16"], in: "تم التصدير · 1080P · 9:16")
        #expect(glued[0] < glued[1])
        let english = offsets(of: ["1080P", "9:16"], in: "EXPORTED · \(BidiText.list(["1080P", "9:16"], rightToLeft: false))")
        #expect(english[0] < english[1], "English is as it was: 1080P, then 9:16")
    }

    /// Read left to right, the line is the words alone: no invisible mark in what VoiceOver reads or a test looks for (Script
    /// details' "4:5 · 1080p30" carried four, 21/11).
    @Test func aLineReadLeftToRightIsTheWordsAlone() {
        #expect(BidiText.list(["4:5", "1080p30"], rightToLeft: false) == "4:5 · 1080p30")
        #expect(BidiText.list(["4:5", "1080p30"], rightToLeft: true).unicodeScalars.contains("\u{2068}"))
    }

    /// A line that starts with a Latin piece ("1080p · captions on") took the direction of its first letter: left to right,
    /// its Arabic last for a reader from the right.
    @Test func aListStartingInLatinFollowsTheInterface() {
        let captions = "مع التسميات التوضيحية"
        let arabic = offsets(of: ["1080p", captions], in: BidiText.list(["1080p", captions], rightToLeft: true))
        #expect(arabic[0] > arabic[1], "1080p first from the right (\(arabic))")
        let english = offsets(of: ["1080p", "captions on"], in: BidiText.list(["1080p", "captions on"], rightToLeft: false))
        #expect(english[0] < english[1])
    }

    @Test func aCountWithoutLettersPointsTheLayoutsWay() {
        let rightToLeft = BidiText.reading("×3 ›", rightToLeft: true)
        for base in [nil, CTWritingDirection.leftToRight, .rightToLeft] {
            let place = offsets(of: ["×", "›"], in: rightToLeft, base: base)
            #expect(place[1] < place[0], "the angle is on the outer side, the left (\(String(describing: base)): \(place))")
        }
        #expect(BidiText.reading("×3 ›", rightToLeft: false) == "×3 ›")
        let leftToRight = offsets(of: ["×", "›"], in: "×3 ›")
        #expect(leftToRight[0] < leftToRight[1])
    }
}
