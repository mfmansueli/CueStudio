//
//  RecognizerLimit.swift
//  Cue Studio
//

import Foundation
import Speech

/// The system runs two speech recognizers at once for an app (measured on an iPhone 15 Pro, iOS 27.2) and refuses the third: "Maximum
/// number of recognizers reached". One that was just stopped takes a moment to let go, and another part of Cue may still be listening
/// to a take, so whoever is refused waits for its turn instead of failing.
nonisolated enum RecognizerLimit {
    /// `SFSpeechErrorDomain` 16, which the framework has no name for.
    private static let code = 16

    static func isReached(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == SFSpeechError.errorDomain && error.code == code
    }

    /// What `listen` gives, asked again every `pause` while the limit is reached, `attempts` times at most: then the refusal goes up.
    /// Any other error goes up at once, and so does a stop.
    static func waitingForRoom<Heard>(
        attempts: Int = 30, pause: Duration = .milliseconds(500), _ listen: () async throws -> Heard
    ) async throws -> Heard {
        for _ in 1..<max(1, attempts) {
            do {
                return try await listen()
            } catch where isReached(error) {
                try await Task.sleep(for: pause)
            }
        }
        return try await listen()
    }
}
