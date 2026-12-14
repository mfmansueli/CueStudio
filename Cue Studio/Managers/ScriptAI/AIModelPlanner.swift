//
//  AIModelPlanner.swift
//  Cue Studio
//

import Foundation

/// Chooses the model for a request from what the models can do *in the request's languages*. Apple
/// Intelligence being available says nothing about a language: Cue's Hindi, Indonesian, Arabic and
/// Thai, for one, aren't among the languages the device model writes. A translation needs both the
/// source and the target.
///
/// Private Cloud Compute is only a candidate when the app offers it (`AIModelCapabilities.cloudStatus`
/// is nil without the entitlement) and its own language list covers the request. A language it couldn't answer for (`AILocaleSupport.unknown`)
/// keeps it out of this request, never out of the next.
nonisolated struct AIModelPlanner: Sendable {
    let capabilities: AIModelCapabilities

    func plan(_ task: AIModelRoute.Task, languages: [Locale], checksFallback: Bool = true) async -> Result<AIPlan, AIPlanFailure> {
        let device = capabilities.deviceStatus
        let deviceMissing = languages.first { !capabilities.deviceSupports($0) }
        let deviceUsable = device == .available && deviceMissing == nil

        let cloud = capabilities.cloudStatus
        if task != .freePrompt, deviceUsable, !checksFallback {
            return .success(AIPlan(route: .onDevice, usable: [.onDevice], deferredCloudLanguages: cloud == .available ? languages : nil))
        }
        var cloudMissing: Locale?
        var cloudUndetermined = false
        if cloud == .available {
            // A language it doesn't write settles it; one it couldn't answer for (offline, too slow) leaves it out this time only.
            for locale in languages {
                let support = await cloudSupport(locale)
                if support == .unsupported {
                    cloudMissing = locale
                    break
                }
                if support == .unknown { cloudUndetermined = true }
            }
        }
        let cloudUsable = cloud == .available && cloudMissing == nil && !cloudUndetermined

        let usable = Set([deviceUsable ? AIModelRoute.onDevice : nil, cloudUsable ? .privateCloud : nil].compactMap { $0 })
        if let route = AIModelRoute.choose(for: task, onDeviceAvailable: deviceUsable, privateCloudAvailable: cloudUsable) {
            return .success(AIPlan(route: route, usable: usable))
        }
        return .failure(Self.failure(
            device: device, deviceMissing: deviceMissing, cloudMissing: cloudMissing, cloudUndetermined: cloudMissing == nil && cloudUndetermined
        ))
    }

    /// Whether Private Cloud Compute writes `locale`, within `AIRequestPolicy.cloudLookupDeadline`: an answer that doesn't come in time is
    /// `unknown`, as one that failed.
    func cloudSupport(_ locale: Locale) async -> AILocaleSupport {
        let capabilities = capabilities
        return await AIRequestDeadline.value(within: AIRequestPolicy.cloudLookupDeadline) { await capabilities.cloudSupports(locale) } ?? .unknown
    }

    /// What can be told at once, without waiting for a request: why no model can take `languages`, or
    /// nil when the device model can. Private Cloud Compute's own language list is only asked in
    /// `plan`, so while the cloud is available this doesn't rule anything out.
    func quickFailure(languages: [Locale]) -> AIPlanFailure? {
        let device = capabilities.deviceStatus
        let deviceMissing = languages.first { !capabilities.deviceSupports($0) }
        if device == .available, deviceMissing == nil { return nil }
        if capabilities.cloudStatus == .available { return nil }
        return Self.failure(device: device, deviceMissing: deviceMissing, cloudMissing: nil, cloudUndetermined: false)
    }

    /// The reason to tell: a device that can't run Apple Intelligence, or has it off, says so whatever
    /// the language; otherwise a language no available model writes; otherwise the model is getting ready. A language the device model
    /// doesn't write, which Private Cloud Compute couldn't say whether it does (`cloudUndetermined`), is not called unsupported: it may be
    /// written there in a moment.
    private static func failure(
        device: AIModelStatus, deviceMissing: Locale?, cloudMissing: Locale?, cloudUndetermined: Bool
    ) -> AIPlanFailure {
        switch device {
        case .deviceNotEligible: return .deviceNotSupported
        case .turnedOff: return .turnedOff
        case .siriLanguageDiffers: return .siriLanguageDiffers
        case .available, .preparing, .quotaReached:
            if deviceMissing != nil, cloudUndetermined { return .cloudUndetermined }
            // Waiting won't help a language the model doesn't write.
            if let missing = deviceMissing ?? cloudMissing { return .unsupportedLanguage(missing.language) }
            return .modelPreparing
        }
    }
}
