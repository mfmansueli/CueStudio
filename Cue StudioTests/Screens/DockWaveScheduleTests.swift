//
//  DockWaveScheduleTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The owner's rules for the dock's wave (17/12/2026): once each time Scripts is arrived at, 2.5 s after it is still; never while the creator is
/// busy; and never again once two different buttons of the row were used. No daily cap and no cap on waves.
@Suite("DockWaveSchedule")
struct DockWaveScheduleTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Scripts arrived at and still from `now`.
    private func arrived(_ schedule: DockWaveSchedule = DockWaveSchedule()) -> DockWaveSchedule {
        var schedule = schedule
        schedule.arrive()
        schedule.update(isBusy: false, at: now)
        return schedule
    }

    @Test func theFirstWaveComesTwoAndAHalfSecondsAfterScriptsIsStill() {
        let schedule = arrived()
        #expect(schedule.wait(at: now) == 2.5)
        #expect(!schedule.isDue(at: now.addingTimeInterval(2.4)))
        #expect(schedule.isDue(at: now.addingTimeInterval(2.5)))
        #expect(schedule.wait(at: now.addingTimeInterval(10)) == 0)
    }

    @Test func nothingComesBeforeScriptsIsArrivedAt() {
        var schedule = DockWaveSchedule()
        schedule.update(isBusy: false, at: now)
        #expect(schedule.wait(at: now.addingTimeInterval(60)) == nil)
    }

    @Test func onceForEachArrival() {
        var schedule = arrived()
        schedule.played()
        #expect(schedule.wait(at: now.addingTimeInterval(60)) == nil)
        // Back from a sheet, a page, another tab or the background: a new arrival, a new wave (no daily cap).
        for visit in 1...12 {
            schedule.update(isBusy: true, at: now)
            schedule.arrive()
            let back = now.addingTimeInterval(Double(visit) * 30)
            schedule.update(isBusy: false, at: back)
            #expect(schedule.isDue(at: back.addingTimeInterval(2.5)), "visit \(visit)")
            schedule.played()
            #expect(!schedule.isDue(at: back.addingTimeInterval(20)), "visit \(visit) played twice")
        }
    }

    @Test func neverWhileBusyAndBeingBusyStartsTheStillnessAgain() {
        var schedule = arrived()
        schedule.update(isBusy: true, at: now.addingTimeInterval(2))
        #expect(schedule.wait(at: now.addingTimeInterval(30)) == nil)
        let still = now.addingTimeInterval(30)
        schedule.update(isBusy: false, at: still)
        #expect(!schedule.isDue(at: still.addingTimeInterval(2)))
        #expect(schedule.isDue(at: still.addingTimeInterval(2.5)))
    }

    @Test func stillnessIsCountedFromTheFirstQuietMoment() {
        var schedule = arrived()
        // Reading the same quiet again doesn't move where the stillness started.
        schedule.update(isBusy: false, at: now.addingTimeInterval(2))
        #expect(schedule.isDue(at: now.addingTimeInterval(2.5)))
    }

    @Test func anArrivalWhileBusyKeepsItsWaveUntilScriptsIsStill() {
        var schedule = DockWaveSchedule()
        schedule.update(isBusy: true, at: now)
        schedule.arrive()
        #expect(schedule.wait(at: now.addingTimeInterval(10)) == nil)
        schedule.update(isBusy: false, at: now.addingTimeInterval(10))
        #expect(schedule.isDue(at: now.addingTimeInterval(12.5)))
    }

    @Test func stopsForGoodOnceTwoDifferentButtonsWereUsed() {
        var schedule = arrived()
        let first = schedule.used(.platform)
        let again = schedule.used(.platform)
        #expect(first)
        #expect(!again)
        #expect(!schedule.isRetired)
        #expect(schedule.isDue(at: now.addingTimeInterval(2.5)), "one button used, twice: the wave goes on")
        let second = schedule.used(.inspiration)
        #expect(second)
        #expect(schedule.isRetired)
        #expect(schedule.wait(at: now.addingTimeInterval(2.5)) == nil)
        schedule.arrive()
        #expect(schedule.wait(at: now.addingTimeInterval(60)) == nil)
    }

    @Test func buttonsUsedBeforeAreKept() {
        let schedule = arrived(DockWaveSchedule(usedButtons: [.format, .voice]))
        #expect(schedule.isRetired)
        #expect(schedule.wait(at: now.addingTimeInterval(60)) == nil)
    }

    @Test func eachButtonLightsABeatAfterTheOnesShownBeforeIt() {
        let all = Set(DockWaveSchedule.Button.allCases)
        #expect(DockWaveSchedule.Button.allCases.map { DockWaveSchedule.step(of: $0, among: all) } == [0, 1, 2, 3, 4])
        // Without the writer chip (Ultra AI not offered) the lightbulb follows the voice at once.
        let usual: Set<DockWaveSchedule.Button> = [.format, .platform, .voice, .inspiration]
        #expect(DockWaveSchedule.step(of: .inspiration, among: usual) == 3)
        // Without Apple Intelligence there is no voice chip.
        #expect(DockWaveSchedule.step(of: .inspiration, among: [.format, .platform, .inspiration]) == 2)
    }
}
