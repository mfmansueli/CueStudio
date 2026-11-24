//
//  ActivityEnding.swift
//  Cue Studio
//

import UIKit

/// How a share sheet ended, said once (`ActivityView`): the sheet's own word, or, for a sheet that closes on the way back, that the creator went
/// into another app from it and came back while it was still up. Instagram's extension opens Instagram for a Reel and stays open in Cue (an
/// iPhone 15 Pro, 21/11/2026): coming back to it would mean closing it before Cue could ask "Posted on Reels?".
@MainActor
final class ActivityEnding {
    /// How long Cue, back in front, waits for the sheet's own word before saying the creator went to another app: an extension may finish as
    /// its app hands back.
    static let returnGrace = Duration.milliseconds(600)

    var onFinish: (ActivityResult) -> Void = { _ in }
    /// The sheet, for closing it, and what an app's extension left open on it, before the ending is told.
    weak var controller: UIViewController?
    /// Whether Cue went to the background since the sheet came up.
    private(set) var leftCue = false
    private var finished = false
    /// Cue is closing the sheet itself; its own word in the meantime (the extension going) changes nothing.
    private var closing = false
    private var closesOnReturn = false
    private var observers: [NSObjectProtocol] = []
    private let center: NotificationCenter
    private let wait: (Duration) async -> Void

    init(center: NotificationCenter = .default, wait: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }) {
        self.center = center
        self.wait = wait
    }

    /// Starts listening as the sheet comes up. `closesOnReturn`: coming back to Cue with the sheet still up ends it (`wentToAnotherApp`), and
    /// whoever hears it takes the sheet away.
    func watch(closesOnReturn: Bool) {
        guard observers.isEmpty else { return }
        self.closesOnReturn = closesOnReturn
        observers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.leftCue = true }
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.cameBack() }
            },
        ]
    }

    /// The sheet's own word (`completionWithItemsHandler`): only the first ending is told.
    func finish(activityType: String?, completed: Bool, error: Error?) {
        finish(ActivityResult(activityType: activityType, completed: completed, error: error, leftCue: leftCue))
    }

    func stopWatching() {
        observers.forEach(center.removeObserver)
        observers = []
    }

    private func finish(_ result: ActivityResult) {
        guard !finished, !closing else { return }
        finished = true
        stopWatching()
        onFinish(result)
    }

    private func cameBack() {
        guard closesOnReturn, leftCue, !finished else { return }
        Task { [weak self, wait] in
            await wait(Self.returnGrace)
            self?.closeSheetThenFinish()
        }
    }

    /// The sheet goes, with the extension still open on it, and only once it's gone is the ending told, as a sheet that finishes closes itself
    /// before saying so. Told while the sheet was still leaving, the question that comes next came up full screen over it (an iPhone 15 Pro,
    /// 21/11/2026). `presentingViewController` is whoever brought the sheet up: dismissing from it takes the sheet and all above it, never itself.
    private func closeSheetThenFinish() {
        guard !finished, !closing else { return }
        guard let presenter = controller?.presentingViewController, presenter.presentedViewController != nil else {
            return finish(.wentToAnotherApp(activityType: nil))
        }
        closing = true
        // Held until the sheet is gone: SwiftUI lets go of the coordinator as its sheet leaves.
        presenter.dismiss(animated: true) { [self] in
            MainActor.assumeIsolated {
                closing = false
                finish(.wentToAnotherApp(activityType: nil))
            }
        }
    }
}
