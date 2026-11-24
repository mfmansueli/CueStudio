//
//  KeyboardFocus.swift
//  Cue Studio
//

import Observation
import UIKit

/// Whether the iPad's focus system has an item (a slider or a button reached with Tab): its arrows are that control's then, not the menu
/// bar's (`CueCommands` leaves ← → alone while it does).
@MainActor
@Observable
final class KeyboardFocus {
    static let shared = KeyboardFocus()

    private(set) var holdsItem = false
    @ObservationIgnored private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(forName: UIFocusSystem.didUpdateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardFocus.shared.holdsItem = Self.focusedItemExists() }
        }
    }

    /// Whether the key window's focus system has an item now.
    private static func focusedItemExists() -> Bool {
        let window = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let window, let system = UIFocusSystem.focusSystem(for: window) else { return false }
        return system.focusedItem != nil
    }
}
