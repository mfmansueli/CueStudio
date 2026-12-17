//
//  DockWaveSchedule.swift
//  Cue Studio
//

import Foundation

/// When a soft wave runs through the buttons on top of the Scripts dock (`DockWaveLight`; the owner, 17/12/2026: many creators never tap
/// them): once each time Scripts is arrived at (opened, its tab picked again, a sheet, a cover or a page over it closed, Cue back from the
/// background), after the screen has been still for `stillness` seconds. Never while the creator is busy (typing, scrolling, dictating, a
/// notice, VoiceOver, Reduce Motion): being busy starts the stillness again, and the arrival keeps its wave until it is still. It stops for
/// good once the creator has used two different buttons of the row: they have found them. Pure: the time is given.
nonisolated struct DockWaveSchedule: Equatable, Sendable {
    /// The buttons of the dock's first row, left to right as the row shows them.
    enum Button: String, CaseIterable, Sendable {
        case format, platform, voice, writer, inspiration
    }

    /// How long Scripts is still before the wave comes.
    static let stillness: TimeInterval = 2.5
    /// How many different buttons the creator has to have used for the wave to stop for good.
    static let buttonsToFind = 2

    /// The buttons the creator has used (kept by `DockWaveService`).
    private(set) var usedButtons: Set<Button>
    /// How many times Scripts was arrived at.
    private(set) var arrivals = 0
    /// The arrival whose wave has played.
    private var playedArrival = 0
    /// Since when nothing has kept the wave away; nil while the creator is busy.
    private var stillSince: Date?

    init(usedButtons: Set<Button> = []) {
        self.usedButtons = usedButtons
    }

    /// The creator has found the buttons: no wave again.
    var isRetired: Bool { usedButtons.count >= Self.buttonsToFind }

    /// Scripts is in front again: this arrival has a wave coming.
    mutating func arrive() {
        arrivals += 1
    }

    /// The creator is busy (or nothing is in the way any more, from `now`).
    mutating func update(isBusy: Bool, at now: Date) {
        stillSince = isBusy ? nil : (stillSince ?? now)
    }

    /// The seconds left before the wave is due; nil when none is coming (it stopped for good, this arrival's has played, or the creator is
    /// busy).
    func wait(at now: Date) -> TimeInterval? {
        guard !isRetired, arrivals > playedArrival, let stillSince else { return nil }
        return max(0, Self.stillness - now.timeIntervalSince(stillSince))
    }

    func isDue(at now: Date) -> Bool { wait(at: now) == 0 }

    /// This arrival's wave went through the row.
    mutating func played() {
        playedArrival = arrivals
    }

    /// The creator tapped `button`; true when it is one they hadn't used before.
    @discardableResult
    mutating func used(_ button: Button) -> Bool {
        usedButtons.insert(button).inserted
    }

    /// Where `button` is in the wave among the buttons `shown` (0 for the first): each lights a beat after the one before it.
    static func step(of button: Button, among shown: Set<Button>) -> Int {
        Button.allCases.prefix { $0 != button }.filter(shown.contains).count
    }
}
