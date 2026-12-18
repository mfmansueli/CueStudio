//
//  BeforeYouEditPresentation.swift
//  Cue Studio
//

import SwiftUI

/// Presents Before you edit and, once it has gone, hands on what was chosen: the editor's cover can't rise while the sheet is still going down.
struct BeforeYouEditPresentation: ViewModifier {
    @Binding var sheet: BeforeYouEditViewModel?
    let onRecord: (ScriptPlace) -> Void
    let onEdit: (PartsOpening) -> Void
    @State private var chosen: Chosen?

    private enum Chosen {
        case record(ScriptPlace)
        case edit(PartsOpening)
    }

    func body(content: Content) -> some View {
        content.cueSheet(item: $sheet, onDismiss: handOn) { sheet in
            BeforeYouEditSheet(
                viewModel: sheet,
                onRecord: { place in
                    chosen = .record(place)
                    self.sheet = nil
                },
                onEdit: { opening in
                    chosen = .edit(opening)
                    self.sheet = nil
                }
            )
        }
    }

    private func handOn() {
        defer { chosen = nil }
        switch chosen {
        case .record(let place): onRecord(place)
        case .edit(let opening): onEdit(opening)
        case nil: break
        }
    }
}

extension View {
    /// Before you edit, while `sheet` is set (`PartsEditEntry.beforeYouEdit`).
    func beforeYouEdit(
        _ sheet: Binding<BeforeYouEditViewModel?>, onRecord: @escaping (ScriptPlace) -> Void, onEdit: @escaping (PartsOpening) -> Void
    ) -> some View {
        modifier(BeforeYouEditPresentation(sheet: sheet, onRecord: onRecord, onEdit: onEdit))
    }
}
