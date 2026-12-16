//
//  SecondListen.swift
//  Cue Studio
//

import Foundation

/// Two ways of hearing the same take, so one that doesn't work on this iPhone never leaves it without captions: the language's
/// recognizer together with the dictation that only times its words, then the recognizer alone, then the dictation alone. What the
/// creator reads is the first way's error, and only when no other gave a word.
nonisolated enum SecondListen {
    /// The words `first` hears. Where it fails, or hears nothing and `whenNothingIsHeard`, the ones `second` does. A take where one
    /// heard nothing and the other couldn't listen has no speech. Throws `first`'s error when neither gave a word after it failed,
    /// and `CancellationError` when the task is cancelled, without trying again.
    static func words(
        whenNothingIsHeard: Bool, first: () async throws -> [TimedWord], second: () async throws -> [TimedWord]
    ) async throws -> [TimedWord] {
        let failure: any Error
        do {
            let words = try await first()
            guard words.isEmpty, whenNothingIsHeard else { return words }
            return (try await attempt(second)) ?? []
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            failure = error
        }
        guard let words = try await attempt(second), !words.isEmpty else { throw failure }
        return words
    }

    /// What `listen` hears, nil when it fails; only a stop goes up.
    private static func attempt(_ listen: () async throws -> [TimedWord]) async throws -> [TimedWord]? {
        do {
            return try await listen()
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            return nil
        }
    }
}
