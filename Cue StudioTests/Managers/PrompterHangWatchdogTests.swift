//
//  PrompterHangWatchdogTests.swift
//  Cue StudioTests
//

import Foundation
import os
import Testing
@testable import Cue_Studio

/// A frozen teleprompter is reported once, as "Prompter.hang", with the prompter's state and nothing the creator wrote; a suspended app is
/// never taken for a frozen one.
@Suite("Prompter hang watchdog")
struct PrompterHangWatchdogTests {
    /// A clock and the reports, shared with the watchdog's closures.
    private final class World: Sendable {
        let now = OSAllocatedUnfairLock(initialState: 100.0)
        let reports = OSAllocatedUnfairLock(initialState: [PrompterHangReport]())

        func advance(_ seconds: Double) { now.withLock { $0 += seconds } }
        var reported: [PrompterHangReport] { reports.withLock { $0 } }
    }

    private func makeWatchdog(_ world: World) -> PrompterHangWatchdog {
        PrompterHangWatchdog(clock: { world.now.withLock { $0 } }, report: { report in world.reports.withLock { $0.append(report) } })
    }

    @Test func aMainThreadThatKeepsBeatingIsNeverReported() {
        var watch = HangWatch()
        for second in 0..<100 {
            watch.beat(at: Double(second) * 0.5)
            #expect(watch.check(at: Double(second) * 0.5 + 0.6) == nil)
        }
    }

    @Test func aFreezeIsReportedOnceUntilTheMainThreadAnswersAgain() {
        var watch = HangWatch()
        watch.beat(at: 0)
        #expect(watch.check(at: 1.9) == nil)
        #expect(watch.check(at: 2.5) == .froze(seconds: 2.5))
        #expect(watch.check(at: 30) == nil, "one report for one freeze")
        watch.beat(at: 31)
        #expect(watch.check(at: 34) == .froze(seconds: 3), "a second freeze is a second report")
    }

    @Test func pausedNothingCounts() {
        var watch = HangWatch()
        watch.beat(at: 0)
        watch.pause()
        #expect(watch.check(at: 600) == nil, "Cue was in the background, not frozen")
    }

    @Test func theWatchdogReportsTheStateItLastSaw() {
        let world = World()
        let watchdog = makeWatchdog(world)
        let state = PrompterHangReport.State(mode: "selfie", scrollMode: "steady", isPlaying: true, isRecording: false, isCountingDown: true, isPlaced: true)
        watchdog.beat(state)
        world.advance(1)
        watchdog.check()
        #expect(world.reported.isEmpty)
        world.advance(4)
        watchdog.check()
        watchdog.check()
        #expect(world.reported.count == 1)
        let report = world.reported.first
        #expect(report?.state == state && report?.seconds == 5)
        watchdog.pause()
        world.advance(60)
        watchdog.check()
        #expect(world.reported.count == 1)
    }

    /// Only the prompter's state and how long: no script, title or words can be in it.
    @Test func theReportCarriesNothingTheCreatorMade() {
        let report = PrompterHangReport(state: PrompterHangReport.State(), seconds: 90.4)
        #expect(Set(report.keys.keys) == ["seconds", "mode", "scrollMode", "playing", "recording", "countingDown", "placed"])
        #expect(report.keys["seconds"] as? Int == 90)
        #expect(PrompterHangReport.domain == "Prompter.hang")
    }

    /// Tests run with telemetry off: the prompter never starts the watchdog, and a report asked for anyway sends nothing.
    @MainActor
    @Test func testsNeverWatchOrSend() {
        #expect(!TelemetryManager.watchesPrompterHangs)
        TelemetryManager.record(PrompterHangReport(state: PrompterHangReport.State(), seconds: 3))
    }
}
