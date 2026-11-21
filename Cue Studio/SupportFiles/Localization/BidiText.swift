//
//  BidiText.swift
//  Cue Studio
//

import Foundation

/// Pieces that read left to right by themselves (a resolution, a ratio, a count) in a line that may be read right to left.
/// The Unicode bidirectional algorithm glues neighbouring pieces of Latin letters and digits into one left-to-right run, and a
/// line without a letter of its own takes no direction: « تم التصدير · 1080P · 9:16 » met 9:16 before 1080P, and a recorded
/// script's "×3 ›" pointed right in Arabic (the Arabic store pictures, 20/11).
nonisolated enum BidiText {
    /// First strong isolate … pop directional isolate: a piece the line around it orders as one, read inside as it is written.
    private static let isolate = (open: "\u{2068}", close: "\u{2069}")
    /// Right-to-left embedding … pop directional formatting: what it holds reads right to left, whatever the line around it
    /// does. Not the right-to-left isolate (U+2067), which Core Text leaves aside in a line with no right-to-left letter
    /// (measured, 20/11: "×3 ›" kept pointing right).
    private static let rightToLeftEmbedding = (open: "\u{202B}", close: "\u{202C}")

    /// The interface's language is read right to left (Arabic): what the app writes outside a view follows it.
    static var interfaceReadsRightToLeft: Bool {
        (InterfaceLocale.current?.language ?? Locale.current.language).characterDirection == .rightToLeft
    }

    /// `parts` joined by `separator` in the interface's direction: "1080P · 9:16" in English, the same pieces from the right in
    /// Arabic, each one isolated, whether the line starts with a Latin piece or sits in an Arabic sentence. Read left to right the
    /// line is the words alone, with no mark: the isolates change nothing there, and what VoiceOver and a search read stays the
    /// text ("4:5 · 1080p30" in Script details, 21/11).
    static func list(_ parts: [String], separator: String = " · ", rightToLeft: Bool = interfaceReadsRightToLeft) -> String {
        guard rightToLeft else { return parts.joined(separator: separator) }
        return reading(parts.map { isolate.open + $0 + isolate.close }.joined(separator: separator), rightToLeft: true)
    }

    /// `text` without a letter of its own ("×3 ›") read in the layout's direction: right to left it reads « ‹ 3× », the
    /// angle mirrored and on the outer side, as the layout around it is.
    static func reading(_ text: String, rightToLeft: Bool) -> String {
        rightToLeft ? rightToLeftEmbedding.open + text + rightToLeftEmbedding.close : text
    }
}
