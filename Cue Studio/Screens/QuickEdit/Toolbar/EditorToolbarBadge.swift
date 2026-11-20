//
//  EditorToolbarBadge.swift
//  Cue Studio
//

import CoreText
import UIKit

/// The words of a tool's scope badge (`EditorToolbarItem.ScopeBadge`): the short "ALL" ("TODOS" in Portuguese), in capitals, at the
/// icon's corner. The badge is drawn at a fixed size, so what is measured here is what shows.
enum EditorToolbarBadge {
    static let font = UIFont.systemFont(ofSize: EditorGlyph.badge, weight: .heavy)

    /// The badge's words in the app's language.
    static func words(_ badge: EditorToolbarItem.ScopeBadge) -> String { badge.label.uppercased(with: .current) }

    /// How wide `words` are drawn in the badge.
    static func width(of words: String) -> CGFloat {
        ceil((words as NSString).size(withAttributes: [.font: font]).width)
    }

    /// The room least kept between a mark and the capsule's edge, above and below the words.
    static let markRoom: CGFloat = 1.5

    /// The capsule's room above and below `words`: 1 pt, more where the ink rises over the font's line or falls under it (Thai's stacked
    /// marks: « ทั้งหมด »'s ั้ rose over the capsule onto the dark bar and was lost, the Thai store pictures, 20/11; Vietnamese « TẤT CẢ » was
    /// at its edge), so every mark sits on the yellow. Measured on the words' own glyphs, in every language.
    static func verticalPadding(of words: String) -> (top: CGFloat, bottom: CGFloat) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: [.font: font]))
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !ink.isNull, !ink.isEmpty else { return (1, 1) }
        let top = ink.maxY - font.ascender + markRoom, bottom = -ink.minY + font.descender + markRoom
        return (max(1, ceil(top * 2) / 2), max(1, ceil(bottom * 2) / 2))
    }
}
