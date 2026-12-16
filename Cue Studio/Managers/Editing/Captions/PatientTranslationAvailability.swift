//
//  PatientTranslationAvailability.swift
//  Cue Studio
//

import Foundation

/// Asks again before saying this iPhone can't translate a pair: just after the app opens, the system can answer "unsupported" for a pair
/// it offers a moment later (measured on an iPhone 15 Pro, 16/12/2026: Portuguese to Italian, once in six launches), and a creator told
/// "can't" doesn't try again.
nonisolated struct PatientTranslationAvailability: TranslationAvailabilityChecking {
    let checker: TranslationAvailabilityChecking
    /// How long it waits before each new question.
    var pauses: [Duration] = [.milliseconds(700), .milliseconds(1500)]

    func support(from source: Locale.Language, to target: Locale.Language) async -> TranslationSupport {
        var answer = await checker.support(from: source, to: target)
        for pause in pauses where answer == .unsupported {
            guard (try? await Task.sleep(for: pause)) != nil else { return answer }
            answer = await checker.support(from: source, to: target)
        }
        return answer
    }
}
