//
//  DropHighlight.swift
//  Cue Studio
//

import SwiftUI

/// A place things can be dropped on (from Files, Photos or the Finder beside Cue): nothing shows at rest; while something it takes is
/// dragged over it, a yellow outline (`accText`, 3:1 and more on every surface it is drawn on) says it will land here.
struct DropHighlight<Item: Transferable>: ViewModifier {
    let isEnabled: Bool
    let onDrop: ([Item]) -> Void

    @State private var isTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: Metrics.innerRadius, style: .continuous)
                        .strokeBorder(Palette.accText, lineWidth: 2)
                        .padding(6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isTargeted)
            .dropDestination(for: Item.self, isEnabled: isEnabled) { items, _ in
                isTargeted = false
                onDrop(items)
            }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering, .active: isTargeted = true
                default: isTargeted = false
                }
            }
    }
}

extension View {
    /// Takes `Item`s dropped on it, outlined while they are dragged over it.
    func dropHighlight<Item: Transferable>(
        for type: Item.Type, isEnabled: Bool = true, perform action: @escaping ([Item]) -> Void
    ) -> some View {
        modifier(DropHighlight(isEnabled: isEnabled, onDrop: action))
    }
}
