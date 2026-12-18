//
//  TakesPinnedTitle.swift
//  Cue Studio
//

import SwiftUI

/// A section's title in the Takes grid, pinned at the top while its videos scroll under it. It sits on the bar's material only once it is
/// pinned, so the cards never show through its words; at rest it is a title on the sky like any other.
struct TakesPinnedTitle<Title: View>: View {
    @ViewBuilder let title: () -> Title

    @State private var isPinned = false

    var body: some View {
        title()
            .padding(EdgeInsets(top: 22, leading: Metrics.textGutter, bottom: 8, trailing: Metrics.textGutter))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if isPinned { Rectangle().fill(.bar) } }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY <= 0.5 } action: { isPinned = $0 }
    }
}
