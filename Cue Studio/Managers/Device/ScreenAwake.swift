//
//  ScreenAwake.swift
//  Cue Studio
//

import UIKit

/// Keeps the iPhone from locking by itself (`UIApplication.isIdleTimerDisabled`) while anything in Cue needs the screen on: the
/// prompter reading a script, the remote on a stand, an export that has to run with Cue open. One flag, many owners: each one
/// holds it by its own name, and the screen may lock again only when the last one lets go, so the prompter closing never
/// re-enables auto-lock under an export that still runs (or the other way round). On a Mac the display is kept on too
/// (`keepSystemAwake`).
@MainActor
final class ScreenAwake {
    static let shared = ScreenAwake()

    /// The activity that keeps a Mac's display on while anyone holds the screen (`keepSystemAwake`).
    private(set) static var displayActivity: (any NSObjectProtocol)?

    private var owners: Set<String> = []
    /// Sets the system's flag; a test records it instead.
    private let apply: @MainActor (Bool) -> Void

    init(apply: @escaping @MainActor (Bool) -> Void = { ScreenAwake.keepSystemAwake($0) }) {
        self.apply = apply
    }

    /// Whether someone holds the screen on.
    var isHeld: Bool { !owners.isEmpty }

    /// `owner` needs the screen on. Holding twice under one name is holding once.
    func hold(_ owner: String) {
        let wasHeld = isHeld
        owners.insert(owner)
        if !wasHeld { apply(true) }
    }

    /// `owner` no longer needs it; auto-lock comes back once nobody does. Letting go of what isn't held changes nothing.
    func release(_ owner: String) {
        guard owners.remove(owner) != nil, owners.isEmpty else { return }
        apply(false)
    }

    /// The system's side. On a Mac, where Cue runs as an iPad app, `isIdleTimerDisabled` does nothing (no assertion in
    /// `pmset -g assertions`, macOS 27.2.1, 23/11/2026) and the display dims and sleeps at the Mac's own timeout in the middle of a
    /// read nobody touches the Mac for: there an activity that keeps the display on is held as well, and ended with the last owner.
    static func keepSystemAwake(_ awake: Bool, onMac: Bool = ProcessInfo.processInfo.isiOSAppOnMac) {
        UIApplication.shared.isIdleTimerDisabled = awake
        guard onMac else { return }
        if awake {
            guard displayActivity == nil else { return }
            displayActivity = ProcessInfo.processInfo.beginActivity(
                options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Cue Studio keeps the display on for the teleprompter, the remote or an export"
            )
        } else if let activity = displayActivity {
            ProcessInfo.processInfo.endActivity(activity)
            displayActivity = nil
        }
    }
}
