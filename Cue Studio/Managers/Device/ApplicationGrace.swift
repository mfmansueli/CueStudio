//
//  ApplicationGrace.swift
//  Cue Studio
//

import UIKit

/// The few seconds iOS gives an app that leaves (`beginBackgroundTask`), ended by whoever comes first: the work, or iOS when
/// the time is up. Ended once, however many times it is asked to.
@MainActor
final class ApplicationGrace {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    /// Asks iOS for the time; the closure returned gives it back.
    static func begin(named name: String) -> @MainActor () -> Void {
        let grace = ApplicationGrace()
        // iOS calls this on the main thread when the time is up, and the time must be given back before it returns: ended later
        // (a Task runs after the app may already be frozen), iOS ends the app instead of suspending it.
        grace.identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [grace] in
            grace.end()
        }
        return { grace.end() }
    }

    private func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
