//
//  CueSectionHeader.swift
//  Cue Studio
//

import SwiftUI

/// The header of a section of a grouped list: small, bold capitals in the quiet ink, as the boards draw it (the system's own header is
/// larger and in title case since iOS 26). A heading for VoiceOver also where it isn't a List's section header (a page that scrolls).
struct CueSectionHeader: View {
    private let text: Text

    init(_ key: LocalizedStringKey) {
        text = Text(key)
    }

    init(verbatim string: String) {
        text = Text(verbatim: string)
    }

    var body: some View {
        text
            .cueFont(.footnote, weight: .semibold)
            .textCase(.uppercase)
            .foregroundStyle(Palette.ink2)
            .accessibilityAddTraits(.isHeader)
    }
}
