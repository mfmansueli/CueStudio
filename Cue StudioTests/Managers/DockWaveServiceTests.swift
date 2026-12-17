//
//  DockWaveServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The dock's wave as the app keeps it: the buttons used are kept between launches, and nothing moves where it is turned off (UI tests
/// without `-uiTestDockWave`).
@MainActor
@Suite("DockWaveService")
struct DockWaveServiceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeDefaults() -> (UserDefaults, String) {
        let name = "dockWave-\(UUID())"
        return (UserDefaults(suiteName: name) ?? .standard, name)
    }

    @Test func playsOnceWhenDue() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = DockWaveService(defaults: defaults)
        service.arrived()
        service.update(isBusy: false, at: now)
        #expect(!service.playIfDue(at: now.addingTimeInterval(1)))
        #expect(service.playIfDue(at: now.addingTimeInterval(2.5)))
        #expect(service.waves == 1)
        #expect(service.isWaving)
        #expect(!service.playIfDue(at: now.addingTimeInterval(5)))
        #expect(service.waves == 1)
    }

    @Test func twoButtonsUsedAreRememberedAcrossLaunches() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let first = DockWaveService(defaults: defaults)
        first.used(.format)
        first.used(.format)
        #expect(!DockWaveService(defaults: defaults).schedule.isRetired)
        first.used(.voice)
        let next = DockWaveService(defaults: defaults)
        #expect(next.schedule.isRetired)
        next.arrived()
        next.update(isBusy: false, at: now)
        #expect(next.wait(at: now) == nil)
        #expect(!next.playIfDue(at: now.addingTimeInterval(10)))
    }

    @Test func nothingMovesWhenTurnedOff() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let service = DockWaveService(defaults: defaults, moves: false)
        service.arrived()
        service.update(isBusy: false, at: now)
        #expect(service.wait(at: now) == nil)
        #expect(!service.playIfDue(at: now.addingTimeInterval(10)))
        #expect(service.waves == 0)
    }

    @Test func aWaveTakesAboutASecond() {
        #expect(abs(DockWaveService.length - 1.04) < 0.001)
    }
}
