//
//  ToastService+GuideHidden.swift
//  Cue Studio
//

import Foundation

extension ToastService {
    /// ✕ on the first voyage's Share tip put the whole guide away, which the ✕ doesn't say: the toast does, with Undo. Left alone, the guide
    /// stays hidden. ("Hide guide" in the steps' sheet says where the guide goes by itself: no toast there.)
    func showGuideHidden(undo: @escaping @MainActor () -> Void) {
        show(String(localized: "Guide hidden"), action: ToastAction(title: String(localized: "Undo"), perform: undo))
    }
}
