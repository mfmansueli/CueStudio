//
//  TextLines.swift
//  Cue Studio
//

import Foundation

/// How a text's words fall on its lines at a size (`TextOverlayRenderer.lines(of:)`): what tells whether a picture of it drawn
/// at another size, scaled, is still the same picture.
nonisolated struct TextLines: Equatable, Sendable {
    /// Where each line starts (UTF-16, in the text's `displayText`).
    var starts: [Int] = []
    /// How long the longest one is, in times the letters' size.
    var length: CGFloat = 0

    /// Drawn with these lines, scaled, a text looks as with `other`: they start at the same letters and are as long. A face that
    /// fits its letters to their size (DM Sans, SF Pro) sets small ones wider, so far from where it was drawn it isn't.
    func look(like other: TextLines) -> Bool {
        starts == other.starts && abs(length - other.length) <= max(length, other.length) * 0.01
    }
}
