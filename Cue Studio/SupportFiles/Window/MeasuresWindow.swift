//
//  MeasuresWindow.swift
//  Cue Studio
//

import SwiftUI

/// Measures the window the root fills, safe areas included, into `WindowSize`.
struct MeasuresWindow: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGSize.self, of: \.size) { WindowSize.shared.update($0) }
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Keeps `WindowSize` up to date with the window this view fills (the root only).
    func measuresWindow() -> some View {
        modifier(MeasuresWindow())
    }
}
