//
//  PrompterSections.swift
//  Cue Studio
//

import Foundation

/// The script as the sections the creator moves through while reading (Hook, Body, CTA… as its format has them),
/// for the rail beside the text and the label under it (`ScriptShape`).
nonisolated struct PrompterSections: Equatable, Sendable {
    struct Marker: Equatable, Sendable {
        let label: String
        /// Index of the section's first paragraph.
        let firstParagraph: Int
    }

    let markers: [Marker]

    /// A rail needs at least two stars to say anything.
    var isMeaningful: Bool { markers.count >= 2 }

    init(markers: [Marker]) {
        self.markers = markers
    }

    init(text: String, structure: ScriptStructure) {
        markers = ScriptShape(text: text, structure: structure).sections.map { Marker(label: $0.label, firstParagraph: $0.firstParagraph) }
    }

    /// The section that holds `paragraph`.
    func index(atParagraph paragraph: Int) -> Int {
        markers.lastIndex { $0.firstParagraph <= paragraph } ?? 0
    }

    /// The paragraph on the reading line once the text has scrolled `offset` points, half a line in. Measured from the text's own top
    /// (`paragraphFrames.first`), as `ScriptWords.offset(forWord:)` reads it: the first layout can place paragraph 0 above zero (18 pt with
    /// 22-pt text, 18/12/2026), and raw frames would put the rail one paragraph ahead.
    static func paragraph(atOffset offset: Double, paragraphFrames: [Range<Double>], lineHeight: Double) -> Int {
        let top = paragraphFrames.first?.lowerBound ?? 0
        return paragraphFrames.lastIndex { $0.lowerBound - top <= offset + lineHeight * 0.5 } ?? 0
    }

    /// "HOOK · 1 OF 3".
    func title(at index: Int) -> String {
        guard markers.indices.contains(index) else { return "" }
        return String(localized: "\(markers[index].label.uppercased()) · \(index + 1) OF \(markers.count)")
    }
}

extension PrompterViewModel {
    /// The paragraph on the reading line now, from where the text has scrolled to.
    var readingParagraph: Int {
        PrompterSections.paragraph(atOffset: engine.offset, paragraphFrames: paragraphFrames, lineHeight: lineHeight)
    }

    /// The script's sections, for the rail.
    func makeSections() -> PrompterSections {
        guard let script else { return PrompterSections(markers: []) }
        return PrompterSections(text: script.text, structure: script.structure)
    }
}
