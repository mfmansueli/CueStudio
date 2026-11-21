//
//  AIModelAnswers.swift
//  Cue Studio
//

import Foundation
import os

/// FoundationModels' answers about the models (`AppleAIModelCapabilities`), kept for a second. Asking costs milliseconds each time (the
/// model's bundle is looked up again), and the script page asks several times every time it is drawn: on a long script the AI wrote, it
/// made typing lag (03/11/2026). A second is far shorter than anything that changes the answers (a model getting ready, Apple
/// Intelligence turned on or off), and the next question after it asks again.
///
/// Private Cloud Compute's own languages are asked over the network, and a script in an Auto-detected variant (en-GB, pt-PT) asks them
/// once more for the variant: they are kept for `cloudLifetime`, far longer, since its list doesn't change while the app runs. Only a yes or
/// a no is kept; a lookup that failed (`AILocaleSupport.unknown`) is asked again the next time.
nonisolated final class AIModelAnswers: Sendable {
    private struct Kept {
        var device: (status: AIModelStatus, at: ContinuousClock.Instant)?
        var cloud: (status: AIModelStatus?, at: ContinuousClock.Instant)?
        var supports: [String: (answer: Bool, at: ContinuousClock.Instant)] = [:]
        var cloudSupports: [String: (answer: AILocaleSupport, at: ContinuousClock.Instant)] = [:]
    }

    private let kept = OSAllocatedUnfairLock(uncheckedState: Kept())
    private let lifetime: Duration
    private let cloudLifetime: Duration

    init(lifetime: Duration = .seconds(1), cloudLifetime: Duration = .seconds(3_600)) {
        self.lifetime = lifetime
        self.cloudLifetime = cloudLifetime
    }

    func device(_ ask: () -> AIModelStatus) -> AIModelStatus {
        let now = ContinuousClock.now
        if let device = kept.withLock({ $0.device }), now - device.at < lifetime { return device.status }
        let status = ask()
        kept.withLock { $0.device = (status, now) }
        return status
    }

    func cloud(_ ask: () -> AIModelStatus?) -> AIModelStatus? {
        let now = ContinuousClock.now
        if let cloud = kept.withLock({ $0.cloud }), now - cloud.at < lifetime { return cloud.status }
        let status = ask()
        kept.withLock { $0.cloud = (status, now) }
        return status
    }

    func supports(_ locale: Locale, _ ask: () -> Bool) -> Bool {
        let now = ContinuousClock.now
        let key = locale.identifier
        if let kept = kept.withLock({ $0.supports[key] }), now - kept.at < lifetime { return kept.answer }
        let answer = ask()
        kept.withLock { $0.supports[key] = (answer, now) }
        return answer
    }

    func cloudSupport(_ locale: Locale, _ ask: () async -> AILocaleSupport) async -> AILocaleSupport {
        let now = ContinuousClock.now
        let key = locale.identifier
        if let kept = kept.withLock({ $0.cloudSupports[key] }), now - kept.at < cloudLifetime { return kept.answer }
        let answer = await ask()
        if answer != .unknown { kept.withLock { $0.cloudSupports[key] = (answer, now) } }
        return answer
    }
}
