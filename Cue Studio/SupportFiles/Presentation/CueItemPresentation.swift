//
//  CueItemPresentation.swift
//  Cue Studio
//

import SwiftUI

/// `CuePresentation` for an item: the sheet, cover or popover shows while `item` is set, with the app's services handed on. A full-screen cover
/// closes with VoiceOver's escape unless the screen decides (`CoverEscape`).
struct CueItemPresentation<Item: Identifiable, Presented: View>: ViewModifier {
    let style: CuePresentationStyle
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    var escape: CoverEscape = .dismisses
    let presented: (Item) -> Presented

    @Environment(\.appServices) private var services
    @Environment(SessionSetupService.self) private var session: SessionSetupService?

    func body(content: Content) -> some View {
        switch style {
        case .sheet:
            content.sheet(item: $item, onDismiss: onDismiss) { handedOn($0) }
        case .fullScreenCover:
            content.fullScreenCover(item: $item, onDismiss: onDismiss) { presented in
                switch escape {
                case .dismisses: handedOn(presented).screenEscape { item = nil }
                case .screenDecides: handedOn(presented)
                }
            }
        case .popover(let anchor, let edge):
            content.popover(item: $item, attachmentAnchor: anchor, arrowEdge: edge) { handedOn($0) }
        }
    }

    private func handedOn(_ item: Item) -> some View {
        presented(item).presentedEnvironment(services: services, session: session)
    }
}

extension View {
    /// `sheet(item:onDismiss:content:)`, with the app's services handed on (`CuePresentation`).
    func cueSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(CueItemPresentation(style: .sheet, item: item, onDismiss: onDismiss, presented: content))
    }

    /// `fullScreenCover(item:onDismiss:content:)`, with the app's services handed on (`CuePresentation`); VoiceOver's escape closes it unless
    /// `escape` says the screen decides.
    func cueFullScreenCover<Item: Identifiable, Content: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, escape: CoverEscape = .dismisses,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(CueItemPresentation(style: .fullScreenCover, item: item, onDismiss: onDismiss, escape: escape, presented: content))
    }
}
