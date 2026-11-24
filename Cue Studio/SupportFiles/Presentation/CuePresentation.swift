//
//  CuePresentation.swift
//  Cue Studio
//

import SwiftUI

/// A sheet, full-screen cover or popover that hands what it presents the app's services again, set inside the presentation
/// (`presentedEnvironment`). Every screen Cue presents goes through it (`cueSheet`, `cueFullScreenCover`, `cuePopover`; the
/// `plain_presentation` lint rule flags SwiftUI's own in `Screens/`).
///
/// Why: on a Mac, where Cue runs as an iPad app, SwiftUI first draws a presented screen without its presenter's environment while it
/// builds the window's presentation (`SheetBridge.present` › `PresentationHostingController.init` › `EnvironmentBox.update`). A
/// presented screen that reads a service (`@Environment(PresentationService.self)`) and has a sheet, cover or alert of its own then
/// stops the app: "No Observable object of type PresentationService found" (macOS 27.2.1, 23/11/2026: the end of the first flight,
/// the prompter, a take, Find inspiration, the Logbook). Setting the services on the presenting view or on the scene doesn't help;
/// setting them inside the presentation does. They are the objects the screen would inherit, so the iPhone and the iPad see no
/// difference. Reproduced in a 30-line app (an `@Observable` model set with `.environment` on the root; a sheet whose view reads it
/// and has `.sheet` or `.alert`), kept for a report to Apple.
///
/// A full-screen cover also closes with VoiceOver's escape, unless the screen decides (`CoverEscape`, `ScreenEscape`).
struct CuePresentation<Presented: View>: ViewModifier {
    let style: CuePresentationStyle
    @Binding var isPresented: Bool
    let onDismiss: (() -> Void)?
    var escape: CoverEscape = .dismisses
    let presented: () -> Presented

    @Environment(\.appServices) private var services
    @Environment(SessionSetupService.self) private var session: SessionSetupService?

    func body(content: Content) -> some View {
        switch style {
        case .sheet:
            content.sheet(isPresented: $isPresented, onDismiss: onDismiss) { handedOn }
        case .fullScreenCover:
            content.fullScreenCover(isPresented: $isPresented, onDismiss: onDismiss) {
                switch escape {
                case .dismisses: handedOn.screenEscape { isPresented = false }
                case .screenDecides: handedOn
                }
            }
        case .popover(let anchor, let edge):
            content.popover(isPresented: $isPresented, attachmentAnchor: anchor, arrowEdge: edge) { handedOn }
        }
    }

    private var handedOn: some View {
        presented().presentedEnvironment(services: services, session: session)
    }
}

extension View {
    /// `sheet(isPresented:onDismiss:content:)`, with the app's services handed on (`CuePresentation`).
    func cueSheet<Content: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(CuePresentation(style: .sheet, isPresented: isPresented, onDismiss: onDismiss, presented: content))
    }

    /// `fullScreenCover(isPresented:onDismiss:content:)`, with the app's services handed on (`CuePresentation`); VoiceOver's escape closes it
    /// unless `escape` says the screen decides.
    func cueFullScreenCover<Content: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, escape: CoverEscape = .dismisses,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(CuePresentation(style: .fullScreenCover, isPresented: isPresented, onDismiss: onDismiss, escape: escape, presented: content))
    }

    /// `popover(isPresented:attachmentAnchor:arrowEdge:content:)`, with the app's services handed on (`CuePresentation`).
    func cuePopover<Content: View>(
        isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(CuePresentation(
            style: .popover(attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge), isPresented: isPresented, onDismiss: nil,
            presented: content
        ))
    }
}
