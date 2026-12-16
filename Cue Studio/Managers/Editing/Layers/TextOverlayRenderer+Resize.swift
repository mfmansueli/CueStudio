//
//  TextOverlayRenderer+Resize.swift
//  Cue Studio
//

import CoreText
import UIKit

/// A still text resized, the same way wherever it is done (two fingers, the corner handle, Text style's Size, VoiceOver's
/// Bigger and Smaller): its letters change size and its lines keep the room they have on the video, so smaller letters join
/// in fewer lines and bigger ones break in more. The block that comes out (`TextBlock`) is all the preview and the export
/// draw from, so they never disagree.
nonisolated extension TextOverlayRenderer {
    /// `text` with letters of `size` (within its limits), its lines as long as its room, or as its longest word when that is
    /// longer: no word is cut in two. What it draws around its letters grows with them. The same size always gives the same
    /// text, however it got there. With keyframes (they grow it) or as a graphic, only the size changes.
    static func resized(_ text: TextOverlay, to size: Double) -> TextOverlay {
        var changed = text
        changed.size = min(max(size, TextOverlay.sizeRange.lowerBound), TextOverlay.sizeRange.upperBound)
        guard text.graphic == nil, text.keyframes.isEmpty, changed.size != text.size else { return changed }
        changed.block = TextBlock(width: currentLineWidth(of: text), size: text.block?.size ?? text.size, room: room(of: text))
        return fitted(changed)
    }

    /// `text` with its lines as long as `width` (points on the design's frame), as a side handle makes them: that is their room
    /// from now on. Its size, and what it draws around its letters, stay.
    static func text(_ text: TextOverlay, withLineWidth width: Double) -> TextOverlay {
        var changed = text
        let anchor = text.block?.size ?? text.size
        let scale = TextBlock(width: width, size: anchor).scale(at: text.size)
        changed.block = TextBlock(width: width / scale, size: anchor, room: .lines(width))
        return changed
    }

    /// `text` with its lines measured again from their room, after its words or its face changed (a longer word needs longer
    /// lines, a shorter one gives them back). A text without a block, or with one saved before blocks had a room, stays as
    /// it is: an edit already made never changes by itself.
    static func fitted(_ text: TextOverlay) -> TextOverlay {
        guard let block = text.block, let room = block.room, text.graphic == nil, text.keyframes.isEmpty else { return text }
        let length = switch room {
        case .frame: frameLineWidth(of: text)
        case .lines(let length): length
        }
        var changed = text
        let width = max(length, longestWordWidth(of: text)) / block.scale(at: text.size)
        changed.block = TextBlock(width: width, size: block.size, room: room)
        return changed
    }

    /// How long `text`'s lines can be on the video. A block saved without a room came either from a pinch in Cue 1.0, which
    /// wrote the frame's own line length (nobody chose it: its room is the frame's), or from a side handle (its room is how
    /// long its lines are now). Lines set by hand never ask for more than the frame's width: bigger letters break instead of
    /// running off the screen.
    static func room(of text: TextOverlay) -> TextBlock.Room {
        guard let block = text.block else { return .frame }
        let widest = Double(referenceWidth)
        switch block.room {
        case .frame: return .frame
        case .lines(let length): return .lines(min(length, widest))
        case nil: return isFrameLineWidth(block, of: text) ? .frame : .lines(min(currentLineWidth(of: text), widest))
        }
    }

    /// `text`'s lines on a frame `frameWidth` wide, as it is drawn there (an effect's are Core Text's, any other's TextKit's).
    /// Only breaks them, so a gesture can ask at every move.
    static func lines(of text: TextOverlay, frameWidth: CGFloat) -> TextLines {
        guard text.graphic == nil, !text.isEmpty, frameWidth > 0 else { return TextLines() }
        let unit = frameWidth / referenceWidth
        let pointSize = CGFloat(text.size) * unit
        var attributes = wordAttributes(of: text, pointSize: pointSize)
        attributes[.paragraphStyle] = paragraphStyle(for: text)
        let string = NSAttributedString(string: text.displayText, attributes: attributes)
        let width = max(1, CGFloat(currentLineWidth(of: text)) * unit)
        if text.effect != nil {
            let framesetter = CTFramesetterCreateWithAttributedString(string as CFAttributedString)
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 100_000), transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
            let lines = (CTFrameGetLines(frame) as? [CTLine]) ?? []
            let longest = lines.map { CTLineGetTypographicBounds($0, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth($0) }.max() ?? 0
            return TextLines(starts: lines.map { CTLineGetStringRange($0).location }, length: CGFloat(longest) / pointSize)
        }
        let storage = NSTextStorage(attributedString: string)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        var starts: [Int] = []
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, _, _, range, _ in
            starts.append(manager.characterRange(forGlyphRange: range, actualGlyphRange: nil).location)
        }
        // As its box is measured: the space a line ends with counts in it, as far as the line has room.
        let drawn = string.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        )
        return TextLines(starts: starts, length: drawn.width / pointSize)
    }

    /// What a line can't be broken inside: the words, between spaces. Japanese, Chinese and Thai put none between theirs: there
    /// a line breaks where the script lets it (between characters, punctuation kept with the one before it; between Thai words).
    static func unbreakablePieces(of words: String) -> [String] {
        words.split(whereSeparator: \.isWhitespace).flatMap { word -> [String] in
            let word = String(word)
            let breaksInside = word.unicodeScalars.contains { WritingScript.japanese.contains($0) || WritingScript.thai.contains($0) }
            guard breaksInside else { return [word] }
            let string = word as NSString
            let all = CFRange(location: 0, length: string.length)
            let tokenizer = CFStringTokenizerCreate(nil, string, all, kCFStringTokenizerUnitLineBreak, nil)
            var pieces: [String] = []
            while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
                let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
                pieces.append(string.substring(with: NSRange(location: range.location, length: range.length)))
            }
            return pieces.isEmpty ? [word] : pieces
        }
    }

    /// The face and letter spacing `text`'s words are set in at `pointSize`: what decides how wide they are.
    static func wordAttributes(of text: TextOverlay, pointSize: CGFloat) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [.font: font(for: text, size: pointSize)]
        if abs(text.tracking) > 0.000_1, TextShaping.allowsLetterSpacing(in: text.displayText) {
            attributes[.kern] = CGFloat(text.tracking) * pointSize
        }
        return attributes
    }

    // MARK: - Private

    /// The longest a line can be in the frame at `text`'s size, as for a text without a block.
    private static func frameLineWidth(of text: TextOverlay) -> Double {
        var plain = text
        plain.block = nil
        return currentLineWidth(of: plain)
    }

    /// `block` is as wide as the frame allowed when it was made: at its size, with the padding of some background, glow or
    /// effect `text` can have had then (they may have changed since).
    private static func isFrameLineWidth(_ block: TextBlock, of text: TextOverlay) -> Bool {
        var plain = text
        plain.size = block.size
        let effects = [text.effect, nil, TextEffect(.headline)]
        return TextOverlayBackground.allCases.contains { background in
            plain.background = background
            return [text.glow, 0].contains { glow in
                plain.glow = glow
                return effects.contains { effect in
                    plain.effect = effect
                    return abs(frameLineWidth(of: plain) - block.width) < 0.001
                }
            }
        }
    }
}
