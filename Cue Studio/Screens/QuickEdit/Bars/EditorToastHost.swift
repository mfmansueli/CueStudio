//
//  EditorToastHost.swift
//  Cue Studio
//

import SwiftUI

/// The editor's toasts: the app's toast (`ToastView`, with its kind's icon) at the top of the preview, for 2 s. They confirm an
/// action or say why one can't happen ("Move the playhead inside the clip"); a tap lets one go early. One with an action
/// ("8 lines deleted" · Undo) shows its button at the end of the pill and stays 4 s (`ToastService`); a pasted look's has Change before
/// its Undo. While the editor is up, the app's hosts under its cover (the root's, the recorder's) leave the toast to it
/// (`ToastService.frontHosts`) instead of drawing it again out of sight; a sheet over the editor (Add media, Add music, a brand kit) draws its own.
struct EditorToastHost: ViewModifier {
    @Environment(ToastService.self) private var toast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let message = toast.message {
                    ToastView(
                        message: message, kind: toast.kind, action: toast.action,
                        // Its button may say what it did ("Undid · Split", "Unlocked"): that toast stays, else this one goes.
                        onAction: { perform(toast.action) },
                        secondaryAction: toast.secondaryAction,
                        onSecondaryAction: { perform(toast.secondaryAction) }
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    // Work under way that ends keeps its pill (`ToastService.pill`): only a new toast comes in anew.
                    .id(toast.pill)
                    .transition(.toast(reduceMotion: reduceMotion))
                    // A plain toast goes with a tap; one with a button keeps its Undo until its time is up.
                    .onTapGesture { if toast.action == nil { toast.dismiss() } }
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.2), value: toast.message)
            .onAppear { toast.frontHostAppeared(editor: true) }
            .onDisappear { toast.frontHostDisappeared(editor: true) }
    }

    /// A button of the toast: what it does, then the toast goes, unless the button put up a toast of its own.
    private func perform(_ action: ToastAction?) {
        let shown = toast.pill
        action?.perform()
        if toast.pill == shown { toast.dismiss() }
    }
}
