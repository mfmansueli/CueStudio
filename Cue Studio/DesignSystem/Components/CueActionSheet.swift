//
//  CueActionSheet.swift
//  Cue Studio
//

import SwiftUI

/// The confirmation the board draws (11.1 "reset confirm"): the page dims, and at the bottom a card with the question in grey and the one action in red,
/// and under it a separate **Cancel** card in bold. iOS 27's `confirmationDialog` opens as a bubble with no Cancel, so this one is Cue's own; it comes up
/// over the tab bar like the system's would, and a tap outside (or VoiceOver's escape) cancels. A `note` under the question, smaller, says what
/// the action can't reach.
struct CueActionSheet: ViewModifier {
    @Binding var isPresented: Bool
    let message: LocalizedStringKey
    var note: LocalizedStringKey?
    let actionTitle: LocalizedStringKey
    let actionIdentifier: String
    let action: () -> Void

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented) {
            VStack(spacing: 8) {
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    VStack(spacing: 6) {
                        Text(message).cueFont(13.5)
                        if let note {
                            Text(note).cueFont(12).accessibilityIdentifier("actionSheet.note")
                        }
                    }
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    Rectangle().fill(Palette.separator).frame(height: 0.5)
                    Button {
                        isPresented = false
                        action()
                    } label: {
                        Text(actionTitle).cueFont(19).foregroundStyle(Palette.danger).frame(maxWidth: .infinity).frame(height: 56)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(actionIdentifier)
                }
                .background(Palette.surface3, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Button { isPresented = false } label: {
                    Text("Cancel").cueFont(19, weight: .semibold).foregroundStyle(Palette.ink).frame(maxWidth: .infinity).frame(height: 56)
                }
                .buttonStyle(.plain)
                .background(Palette.surface3, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityIdentifier("actionSheet.cancel")
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .background(Color.clear.contentShape(Rectangle()).onTapGesture { isPresented = false })
            .presentationBackground(Color.black.opacity(0.4))
            // A container of its own: an identifier on the stack alone would replace the identifiers of the buttons in it.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("actionSheet")
            // VoiceOver's escape is Cancel, as a tap outside is.
            .accessibilityAction(.escape) { isPresented = false }
        }
    }
}

extension View {
    /// A confirmation as the board draws it: a dimmed page, the question and the red action in a card, and Cancel under it.
    func cueActionSheet(
        isPresented: Binding<Bool>, message: LocalizedStringKey, note: LocalizedStringKey? = nil, actionTitle: LocalizedStringKey,
        actionIdentifier: String, action: @escaping () -> Void
    ) -> some View {
        modifier(CueActionSheet(
            isPresented: isPresented, message: message, note: note, actionTitle: actionTitle, actionIdentifier: actionIdentifier, action: action
        ))
    }
}
