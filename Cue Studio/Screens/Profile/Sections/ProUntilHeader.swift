//
//  ProUntilHeader.swift
//  Cue Studio
//

import SwiftUI

/// The first line of the Profile's plan card when Pro won't renew: "Cue Pro", until when (in the plan's place) and "Manage ›". Where the three
/// don't fit whole on one line (a small iPhone, a long language, large text) the date goes under them: it is never cut.
struct ProUntilHeader: View {
    /// "Until Mar 16" (`ProEnding.label`).
    let until: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                name.fixedSize()
                Spacer(minLength: 8)
                date.fixedSize()
                manage
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    name
                    Spacer(minLength: 8)
                    manage
                }
                date.fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var name: some View {
        Text("Cue Pro").cueFont(14).foregroundStyle(Palette.ink)
    }

    /// Mono capitals like the plan's name; VoiceOver reads the words as they are written.
    private var date: some View {
        Text(verbatim: until.uppercased(with: .interface))
            .monoFont(size: 11, weight: .semibold)
            .foregroundStyle(Palette.ink2)
            .accessibilityLabel(Text(verbatim: until))
    }

    private var manage: some View {
        Text("Manage ›").cueFont(14, weight: .semibold).foregroundStyle(Palette.accText).fixedSize()
    }
}
