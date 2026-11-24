//
//  UniverseSealedBadge.swift
//  Cue Studio
//

import SwiftUI

/// "◆ SEALED · DEC 31, 2025" over the map of a year that is over (9.2).
struct UniverseSealedBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .monoFont(size: 10.5, weight: .semibold)
            .interfaceTracking(1)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(minHeight: 28)
            .glassEffect(.regular, in: Capsule())
            .frame(maxWidth: .infinity)
            // The ◆ is only seen: VoiceOver would name the symbol.
            .accessibilityLabel(Text(verbatim: text.replacingOccurrences(of: "◆", with: "").trimmingCharacters(in: .whitespaces)))
            .accessibilityIdentifier("universe.sealedBadge")
    }
}
