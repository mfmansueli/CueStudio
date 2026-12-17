//
//  PrompterHangWatchdog.swift
//  Cue Studio
//

import Foundation
import os

/// Watches the main thread while the teleprompter is on screen: the prompter beats twice a second (`beat`), and a queue of its own checks the
/// beats (`HangWatch`). A main thread silent for two seconds is a frozen teleprompter, reported once as "Prompter.hang"
/// (`TelemetryManager.record(_:)`) from that queue, since the main thread can't: only with "Help improve Cue" on, never in tests or previews,
/// and never anything the creator wrote. Paused while Cue is off screen, so a suspended app is never taken for a frozen one.
nonisolated final class PrompterHangWatchdog: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: (watch: HangWatch(), state: PrompterHangReport.State()))
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "studio.cue.prompter-hang-watchdog", qos: .utility)
    private let report: @Sendable (PrompterHangReport) -> Void
    private let clock: @Sendable () -> TimeInterval

    init(
        clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        report: @escaping @Sendable (PrompterHangReport) -> Void = { TelemetryManager.record($0) }
    ) {
        self.clock = clock
        self.report = report
    }

    deinit {
        timer?.cancel()
    }

    /// Starts checking (the prompter is on screen).
    func start() {
        guard timer == nil else { return }
        beat(PrompterHangReport.State())
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5, leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in self?.check() }
        timer.resume()
        self.timer = timer
    }

    /// Stops checking (the prompter closed).
    func stop() {
        timer?.cancel()
        timer = nil
        pause()
    }

    /// The main thread is answering, in this state.
    func beat(_ state: PrompterHangReport.State) {
        let now = clock()
        lock.withLock {
            $0.watch.beat(at: now)
            $0.state = state
        }
    }

    /// Cue left the screen: nothing counts until the next beat.
    func pause() {
        lock.withLock { $0.watch.pause() }
    }

    /// One check, from the watchdog's queue (tests call it directly).
    func check() {
        let now = clock()
        let found = lock.withLock { held -> PrompterHangReport? in
            guard case let .froze(seconds)? = held.watch.check(at: now) else { return nil }
            return PrompterHangReport(state: held.state, seconds: seconds)
        }
        if let found { report(found) }
    }
}
