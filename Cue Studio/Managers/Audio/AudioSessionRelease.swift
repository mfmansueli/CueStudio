//
//  AudioSessionRelease.swift
//  Cue Studio
//

import AVFAudio
import Synchronization

/// Lets the app's audio session go when the creator leaves the recorder (and the review and editor inside it): the music or podcast
/// that recording or playback interrupted plays on by itself, as it does after a call. Apple's way: deactivate with
/// `.notifyOthersOnDeactivation`, which tells the interrupted app it may resume; a session left active keeps it silent until the
/// creator goes back to it. Deactivating while the app's own audio runs would stop that audio, so every activation `claim`s the
/// session first, and a release goes ahead only when nothing claimed it while it waited.
nonisolated final class AudioSessionRelease: Sendable {
    static let shared = AudioSessionRelease {
        try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// How many times the app has started using the session (capture, playback, the microphone meter, a voice-over).
    private let claims = Mutex(0)
    private let deactivate: @Sendable () throws -> Void

    init(deactivate: @escaping @Sendable () throws -> Void) {
        self.deactivate = deactivate
    }

    /// The app is about to activate the session: a release asked for before now no longer goes ahead. Called on the thread that
    /// activates, before it does: a release deactivating at that moment finishes first.
    func claim() {
        claims.withLock { $0 += 1 }
    }

    /// Deactivates the session `delay` from now, unless the app claimed it in between (the recorder opened again, a sound played).
    /// The wait lets what the creator lands on start its own audio first. Off the main thread, as deactivating waits for the hardware.
    @discardableResult
    func releaseWhenIdle(after delay: Duration = .seconds(1)) async -> Bool {
        let asked = claims.withLock { $0 }
        try? await Task.sleep(for: delay)
        guard !Task.isCancelled else { return false }
        return await Task.detached { [self] in
            claims.withLock { current in
                guard current == asked else { return false }
                return (try? deactivate()) != nil
            }
        }.value
    }
}
