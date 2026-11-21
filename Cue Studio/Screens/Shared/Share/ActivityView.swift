//
//  ActivityView.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// The system share sheet, for items that can't go through `ShareLink`: files that only exist after
/// an async export, or text shared from a confirmation dialog. `onFinish` hears how it ended (`ActivityResult`), once,
/// whether the sheet closed itself or was dismissed.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    /// Coming back to Cue from an app the sheet opened ends the sheet (`ActivityResult.wentToAnotherApp`), for `onFinish` to take it away:
    /// for an app whose extension stays open after opening the app (`ShareDestination.keepsItsExtensionOpen`).
    var closesOnReturn = false
    var onFinish: (ActivityResult) -> Void = { _ in }

    func makeCoordinator() -> ActivityEnding { ActivityEnding() }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        let ending = context.coordinator
        ending.onFinish = onFinish
        ending.controller = controller
        ending.watch(closesOnReturn: closesOnReturn)
        controller.completionWithItemsHandler = { activityType, completed, _, error in
            MainActor.assumeIsolated { ending.finish(activityType: activityType?.rawValue, completed: completed, error: error) }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: UIActivityViewController, coordinator: ActivityEnding) {
        coordinator.stopWatching()
    }
}
