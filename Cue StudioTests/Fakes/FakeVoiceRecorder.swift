//
//  FakeVoiceRecorder.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// A recorder that records nothing: `stop` hands back a made-up file of `length` seconds.
@MainActor
final class FakeVoiceRecorder: VoiceOverRecording {
    var isRecording = false
    var elapsed: TimeInterval = 0
    var allowed = true
    var length: TimeInterval = 4
    private(set) var cancelled = false
    private(set) var starts = 0
    /// The next start waits for `finishStarting()`, like a Bluetooth microphone taking a moment to switch on.
    var holdsNextStart = false
    private var startWaiting: CheckedContinuation<Void, Never>?
    var stoppedByItself: (@MainActor (VoiceOverStop) -> Void)?

    /// Like a call or another app taking the microphone (`.interrupted`), or a file that can't be written (`.failed`).
    func stopOnItsOwn(_ reason: VoiceOverStop) {
        stoppedByItself?(reason)
    }

    func requestPermission() async -> Bool { allowed }

    func start() async throws {
        starts += 1
        if holdsNextStart {
            holdsNextStart = false
            await withCheckedContinuation { startWaiting = $0 }
        }
        isRecording = true
    }

    /// The held start goes on.
    func finishStarting() {
        startWaiting?.resume()
        startWaiting = nil
    }

    func stop() -> (fileName: String, duration: TimeInterval)? {
        guard isRecording else { return nil }
        isRecording = false
        return ("voice-\(UUID().uuidString).m4a", length)
    }

    func cancel() {
        isRecording = false
        cancelled = true
    }
}
