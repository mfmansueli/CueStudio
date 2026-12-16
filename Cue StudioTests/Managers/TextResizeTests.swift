//
//  TextResizeTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// A still text resized (`TextOverlayRenderer.resized`): its lines keep the room they have on the video, so smaller letters
/// join in fewer lines and bigger ones break in more; the room is the frame's, or what a side handle set; a word longer than
/// it stays whole and gives the room back; an edit saved by Cue 1.0 draws as it did until its next resize.
@Suite("Text resize")
struct TextResizeTests {
    private static let frameWidth: CGFloat = 1080

    private func title(_ words: String, preset: TypePreset = .orbit, size: Double = 40) -> TextOverlay {
        var text = TextOverlay(role: .title, look: preset.look(for: .title), preset: preset, span: TimeSpan(start: 0, end: 3))
        text.text = words
        text.size = size
        return text
    }

    /// The words on each line, as the video draws them.
    private func lines(_ text: TextOverlay, frameWidth: CGFloat = frameWidth) -> [String] {
        let words = text.displayText as NSString
        let starts = TextOverlayRenderer.lines(of: text, frameWidth: frameWidth).starts + [words.length]
        return zip(starts, starts.dropFirst()).map { start, end in
            words.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func lineWidth(_ text: TextOverlay) -> Double { TextOverlayRenderer.currentLineWidth(of: text) }

    /// How long the frame lets a text's lines be.
    private func frameRoom(_ text: TextOverlay) -> Double {
        var plain = text
        plain.block = nil
        return lineWidth(plain)
    }

    private static let phrase = "Uma frase comprida que quebra em varias linhas"

    // MARK: - The rule

    @Test(arguments: [TypePreset.orbit, .gold, .headline, .comet])
    func smallerJoinsTheLinesAndBiggerBreaksThem(_ preset: TypePreset) {
        let text = title("Uma frase que quebra em linhas", preset: preset)
        let small = TextOverlayRenderer.resized(text, to: 12)
        let big = TextOverlayRenderer.resized(text, to: 64)
        #expect(lines(small).count == 1, "\(lines(small))")
        #expect(lines(text).count > 1 && lines(big).count > lines(text).count, "\(lines(text)) → \(lines(big))")
        // What it draws is those lines: one tall, and no wider than the frame.
        for shown in [small, big] {
            let box = TextOverlayRenderer.size(for: shown, frameWidth: Self.frameWidth)
            #expect(box.width < Self.frameWidth)
        }
    }

    @Test func theSameSizeIsTheSameTextHoweverItGotThere() {
        let text = title(Self.phrase)
        let straight = TextOverlayRenderer.resized(text, to: 60)
        var round = text
        for size in [52.0, 120, 12, 33, 60] { round = TextOverlayRenderer.resized(round, to: size) }
        #expect(round.block?.size == straight.block?.size && round.block?.room == straight.block?.room)
        #expect(abs(lineWidth(round) - lineWidth(straight)) < 0.000_1)
        #expect(lines(round) == lines(straight))
        // Back at its first size, it draws as it did without a block.
        let back = TextOverlayRenderer.resized(straight, to: text.size)
        #expect(TextOverlayRenderer.size(for: back, frameWidth: Self.frameWidth) == TextOverlayRenderer.size(for: text, frameWidth: Self.frameWidth))
        #expect(lines(back) == lines(text))
    }

    @Test func aWordLongerThanTheRoomStaysWholeAndGivesItBack() {
        let text = title("Extraordinariamente bom")
        let big = TextOverlayRenderer.resized(text, to: 110)
        #expect(lineWidth(big) > frameRoom(big) + 1)
        #expect(lines(big) == ["Extraordinariamente", "bom"])
        let small = TextOverlayRenderer.resized(big, to: 14)
        #expect(abs(lineWidth(small) - frameRoom(small)) < 0.000_1)
        #expect(lines(small) == ["Extraordinariamente bom"])
    }

    @Test(arguments: [12.0, 40, 120]) func theRoomHoldsFromOneEndOfTheSizesToTheOther(_ start: Double) {
        let text = TextOverlayRenderer.text(title("a b c d e f g h", size: start), withLineWidth: 130)
        for size in [12.0, 120] where size != start {
            #expect(abs(lineWidth(TextOverlayRenderer.resized(text, to: size)) - 130) < 0.000_1)
        }
    }

    @Test func linesSetByHandKeepTheirLength() {
        let text = TextOverlayRenderer.text(title(Self.phrase, size: 24), withLineWidth: 180)
        #expect(text.block == TextBlock(width: 180, size: 24, room: .lines(180)))
        for size in [14.0, 27] {
            let resized = TextOverlayRenderer.resized(text, to: size)
            #expect(abs(lineWidth(resized) - 180) < 0.000_1)
            #expect(resized.block?.room == .lines(180))
        }
        // A word longer than that at its new size: as long as the word, and back.
        let big = TextOverlayRenderer.resized(text, to: 60)
        #expect(lineWidth(big) > 181 && big.block?.room == .lines(180))
        #expect(abs(lineWidth(TextOverlayRenderer.resized(big, to: 24)) - 180) < 0.000_1)
        // Longer than the video is wide, they come back to it: bigger letters break instead of running off the screen.
        let off = TextOverlayRenderer.text(title(Self.phrase, size: 24), withLineWidth: 900)
        #expect(abs(lineWidth(off) - 900) < 0.000_1)
        #expect(abs(lineWidth(TextOverlayRenderer.resized(off, to: 26)) - Double(TextOverlayRenderer.referenceWidth)) < 0.000_1)
    }

    @Test func lineBreaksTheCreatorTypedStay() {
        let text = title("ola\ntudo bem\ncom voce")
        let small = TextOverlayRenderer.resized(text, to: 12)
        #expect(lines(small) == ["ola", "tudo bem", "com voce"])
        #expect(lines(TextOverlayRenderer.resized(text, to: 100)).count > 3)
    }

    @Test func whatItDrawsAroundItsLettersGrowsWithThem() {
        var text = title("ola", size: 20)
        text.background = .box
        let big = TextOverlayRenderer.resized(text, to: 40)
        let small = TextOverlayRenderer.size(for: text, frameWidth: Self.frameWidth)
        let grown = TextOverlayRenderer.size(for: big, frameWidth: Self.frameWidth)
        #expect(abs(grown.height / small.height - 2) < 0.06, "\(small) → \(grown)")
    }

    @Test func keyframedTextsAndGraphicsOnlyChangeSize() {
        var moving = title(Self.phrase)
        moving.keyframes = [OverlayKeyframe(time: 0, center: .center)]
        var arrow = title("")
        arrow.graphic = TextGraphic(kind: .arrow)
        for text in [moving, arrow] {
            var expected = text
            expected.size = 70
            #expect(TextOverlayRenderer.resized(text, to: 70) == expected)
        }
        // A pinch's block on a text given keyframes since grows as a whole, as it did.
        var blocked = moving
        blocked.block = TextBlock(width: 300, size: 40)
        #expect(TextOverlayRenderer.resized(blocked, to: 80).block == blocked.block)
    }

    // MARK: - Every face and script

    /// Whatever the face and the size, on a 1080p or a 4K frame, no line starts inside a word.
    @Test(arguments: TextOverlayFont.allCases) func noFaceCutsAWord(_ font: TextOverlayFont) {
        var text = title("Extraordinariamente a transformação começa AGORA", size: 13)
        text.font = font
        for preset in [TextEffect?.none, TextEffect(.gold)] {
            text.effect = preset
            for size in stride(from: 12.0, through: 120, by: 9) {
                let resized = TextOverlayRenderer.resized(text, to: size)
                for width in [CGFloat(608), 1080, 2160, 3840] {
                    let words = Set(resized.displayText.split(separator: " ").map(String.init))
                    let cut = lines(resized, frameWidth: width).flatMap { $0.split(separator: " ").map(String.init) }.filter { !words.contains($0) }
                    #expect(cut.isEmpty, "\(font) \(size) on \(width): \(cut)")
                }
            }
        }
    }

    @Test(arguments: [
        "朝の習慣を変えるだけで、人生が変わる理由とは？", "改变早晨习惯，你的人生就会改变", "เปลี่ยนนิสัยตอนเช้าแล้วชีวิตจะเปลี่ยนไป",
        "아침 습관을 바꾸면 인생이 바뀝니다 정말로", "غيّر عادات الصباح وستتغير حياتك كلها", "सुबह की आदतें बदलो और जीवन बदल जाएगा",
    ])
    func everyScriptBreaksWhereItCan(_ words: String) {
        let text = title(words)
        let small = TextOverlayRenderer.resized(text, to: 12)
        let big = TextOverlayRenderer.resized(text, to: 90)
        #expect(lines(small).count == 1, "\(lines(small))")
        #expect(lines(big).count > 2, "\(lines(big))")
        #expect(lines(big).joined().filter { !$0.isWhitespace } == words.filter { !$0.isWhitespace })
        // Where the script lets a line break, and nowhere else.
        let pieces = TextOverlayRenderer.unbreakablePieces(of: words)
        var starts: Set<String> = []
        for index in pieces.indices { starts.insert(pieces[index...].joined()) }
        var rest = lines(big).map { $0.filter { !$0.isWhitespace } }
        while !rest.isEmpty {
            #expect(starts.contains(rest.joined()), "\(rest.first ?? "")")
            rest.removeFirst()
        }
    }

    /// A picture with less detail (a 4K frame's text under a finger) is the same drawing with fewer pixels.
    @Test func lessDetailIsTheSameDrawing() throws {
        let text = title(Self.phrase)
        let whole = try #require(TextOverlayRenderer.drawing(for: text, frameWidth: 2160))
        let light = try #require(TextOverlayRenderer.drawing(for: text, frameWidth: 2160, detail: 0.4))
        #expect(light.box == whole.box && light.bleed == whole.bleed)
        #expect(abs(light.image.size.width - whole.image.size.width) < 3 && abs(light.image.size.height - whole.image.size.height) < 3)
        let pixels = try #require(light.image.cgImage?.width)
        #expect(abs(CGFloat(pixels) - whole.image.size.width * 0.4) < 2)
    }

    // MARK: - Edits already saved

    /// What a pinch in Cue 1.0 wrote: the frame's line length at the size it started from, no room.
    private func pinchedInFirstVersion(_ text: TextOverlay, to size: Double) throws -> TextOverlay {
        var pinched = text
        pinched.block = TextBlock(width: lineWidth(text), size: text.size)
        pinched.size = size
        let data = try JSONEncoder().encode(pinched)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect((json["block"] as? [String: Any])?["room"] == nil)
        return try JSONDecoder().decode(TextOverlay.self, from: data)
    }

    @Test(arguments: [TypePreset.orbit, .headline, .comet])
    func aPinchFromTheFirstVersionKeepsItsLinesUntilTheNextResize(_ preset: TypePreset) throws {
        let text = title(Self.phrase, preset: preset)
        let saved = try pinchedInFirstVersion(text, to: 70)
        #expect(saved.block?.room == nil)
        // The same lines, bigger, as 1.0 drew it; other words or another face don't change how it is measured.
        #expect(lines(saved).count == lines(text).count)
        #expect(TextOverlayRenderer.fitted(saved) == saved)
        // Nobody chose that length: the next resize breaks the lines in the frame's room.
        let resized = TextOverlayRenderer.resized(saved, to: 72)
        #expect(resized.block?.room == .frame)
        #expect(lines(resized).count > lines(saved).count)
        #expect(abs(lineWidth(resized) - max(frameRoom(resized), TextOverlayRenderer.longestWordWidth(of: resized))) < 0.000_1)
        // Its background changed since: still nobody's choice.
        var boxed = saved
        boxed.background = .pill
        #expect(TextOverlayRenderer.room(of: boxed) == .frame)
    }

    @Test func linesSetByHandInTheFirstVersionKeepTheLengthTheyAreDrawnAt() throws {
        var text = title(Self.phrase, size: 24)
        text.block = TextBlock(width: 160, size: 24)
        text.size = 36
        #expect(TextOverlayRenderer.room(of: text) == .lines(240))
        #expect(abs(lineWidth(TextOverlayRenderer.resized(text, to: 30)) - 240) < 0.000_1)
        // Pinched off the screen since: the frame's width is the most they ask for.
        text.size = 96
        #expect(TextOverlayRenderer.room(of: text) == .lines(Double(TextOverlayRenderer.referenceWidth)))
    }
}
