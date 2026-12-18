//
//  DockWaveService.swift
//  Cue Studio
//

import Foundation

/// The Scripts dock's invitations to its buttons and its field (the owner, 17/12/2026): when the wave runs through the first row
/// (`DockWaveSchedule`, here with the buttons the creator has used kept between launches) and whether the field's resting caret blinks
/// (`DockIdleCaret`). Neither moves under UI tests unless `-uiTestDockWave` asks, so no test and no App Store picture catches them midway.
@MainActor
@Observable
final class DockWaveService {
    /// Goes up each time a wave runs: every button's light (`DockWaveLight`) plays on it, each a beat after the one before.
    private(set) var waves = 0
    /// A wave is going through the row now (about a second): the row lets the lights' halo spill past its edge meanwhile.
    private(set) var isWaving = false
    private(set) var schedule: DockWaveSchedule
    /// The wave plays and the caret blinks (off under UI tests unless `-uiTestDockWave`).
    let moves: Bool

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults, moves: Bool = true) {
        self.defaults = defaults
        self.moves = moves
        let used = defaults.stringArray(forKey: DefaultsKey.dockWaveButtonsUsed) ?? []
        schedule = DockWaveSchedule(usedButtons: Set(used.compactMap(DockWaveSchedule.Button.init(rawValue:))))
    }

    /// How long a wave takes through the row, the last of five buttons included.
    nonisolated static var length: TimeInterval {
        CueMotion.Duration.dockWaveStep + CueMotion.Duration.dockWaveStagger * Double(DockWaveSchedule.Button.allCases.count - 1)
    }

    // MARK: - Moments

    /// Scripts is in front again.
    func arrived() {
        schedule.arrive()
    }

    /// Whether anything keeps the wave away now.
    func update(isBusy: Bool, at now: Date = .now) {
        schedule.update(isBusy: isBusy, at: now)
    }

    /// The seconds left before this arrival's wave; nil when none is coming.
    func wait(at now: Date = .now) -> TimeInterval? {
        moves ? schedule.wait(at: now) : nil
    }

    /// Sends the wave through the row if it is due; true when it went.
    @discardableResult
    func playIfDue(at now: Date = .now) -> Bool {
        guard moves, schedule.isDue(at: now) else { return false }
        schedule.played()
        waves += 1
        isWaving = true
        let wave = waves
        Task {
            try? await Task.sleep(for: .seconds(Self.length))
            if waves == wave { isWaving = false }
        }
        return true
    }

    /// The creator tapped one of the row's buttons: two different ones and the wave stops for good.
    func used(_ button: DockWaveSchedule.Button) {
        guard !schedule.isRetired, schedule.used(button) else { return }
        defaults.set(schedule.usedButtons.map(\.rawValue).sorted(), forKey: DefaultsKey.dockWaveButtonsUsed)
    }
}
