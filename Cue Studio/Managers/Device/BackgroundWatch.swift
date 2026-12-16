//
//  BackgroundWatch.swift
//  Cue Studio
//

import UIKit

/// Whether Cue was off the screen at any moment since this was made. iOS suspends an app that stays away and may then take the connections it
/// had open (Apple's TN2277): back in Cue, a connection found dead says nothing about the creator's internet.
@MainActor
final class BackgroundWatch: NSObject {
    private(set) var leftScreen: Bool

    /// - Parameter isAway: Cue is off the screen already (the polish starts while the creator is still away).
    init(center: NotificationCenter = .default, isAway: Bool = UIApplication.shared.applicationState == .background) {
        leftScreen = isAway
        super.init()
        // Let go by the center itself when this goes.
        center.addObserver(self, selector: #selector(left), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func left() {
        leftScreen = true
    }
}
