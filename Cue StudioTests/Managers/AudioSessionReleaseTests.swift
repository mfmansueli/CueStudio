//
//  AudioSessionReleaseTests.swift
//  Cue StudioTests
//

import Foundation
import Synchronization
import Testing
@testable import Cue_Studio

/// Leaving the recorder lets the audio session go, so the music a take interrupted plays on; never while the app's own audio
/// started in the meantime (deactivating then would stop it).
@Suite("AudioSessionRelease")
struct AudioSessionReleaseTests {
    private final class Deactivations: Sendable {
        let count = Mutex(0)
        let fails: Bool

        init(fails: Bool = false) { self.fails = fails }

        func deactivate() throws {
            count.withLock { $0 += 1 }
            if fails { throw CocoaError(.featureUnsupported) }
        }
    }

    @Test func leavingWithNothingPlayingLetsTheSessionGo() async {
        let calls = Deactivations()
        let release = AudioSessionRelease(deactivate: calls.deactivate)
        release.claim()
        #expect(await release.releaseWhenIdle(after: .milliseconds(10)))
        #expect(calls.count.withLock { $0 } == 1)
    }

    @Test func audioStartedWhileItWaitsKeepsTheSession() async {
        let calls = Deactivations()
        let release = AudioSessionRelease(deactivate: calls.deactivate)
        async let released = release.releaseWhenIdle(after: .milliseconds(300))
        try? await Task.sleep(for: .milliseconds(50))
        // The recorder opened again, or a sound started playing.
        release.claim()
        #expect(await released == false)
        #expect(calls.count.withLock { $0 } == 0)
    }

    @Test func aClaimBeforeTheAskDoesNotHoldTheRelease() async {
        let calls = Deactivations()
        let release = AudioSessionRelease(deactivate: calls.deactivate)
        release.claim()
        release.claim()
        #expect(await release.releaseWhenIdle(after: .zero))
        #expect(calls.count.withLock { $0 } == 1)
    }

    @Test func aRefusedDeactivationSaysSo() async {
        let calls = Deactivations(fails: true)
        let release = AudioSessionRelease(deactivate: calls.deactivate)
        #expect(await release.releaseWhenIdle(after: .zero) == false)
    }

    @Test func aCancelledWaitReleasesNothing() async {
        let calls = Deactivations()
        let release = AudioSessionRelease(deactivate: calls.deactivate)
        let task = Task { await release.releaseWhenIdle(after: .seconds(5)) }
        task.cancel()
        #expect(await task.value == false)
        #expect(calls.count.withLock { $0 } == 0)
    }
}
