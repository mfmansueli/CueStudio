//
//  TranslationState.swift
//  Cue Studio
//

import Foundation

/// Where translating the captions is.
enum TranslationState: Equatable {
    case idle
    /// Asking whether this iPhone can translate between the two languages.
    case checking
    /// The system asks, then downloads `target` (only the first time on this iPhone); the translation follows by itself.
    case downloading(CueLanguage)
    case translating
    /// This iPhone can't translate from `source` (by name) to `target`.
    case unsupported(source: String, target: CueLanguage)
    /// The captions' language couldn't be told.
    case unknownSource
    /// `target` isn't on this iPhone: the download was closed, or didn't end.
    case needsDownload(CueLanguage)
    case failed

    var isWorking: Bool {
        switch self {
        case .checking, .downloading, .translating: true
        case .idle, .unsupported, .unknownSource, .needsDownload, .failed: false
        }
    }

    /// What asking again is called, when it may work.
    var retryLabel: String? {
        switch self {
        case .needsDownload: String(localized: "Download")
        case .failed: String(localized: "Try again")
        case .idle, .checking, .downloading, .translating, .unsupported, .unknownSource: nil
        }
    }

    var message: String? {
        switch self {
        case .idle: nil
        case .checking: String(localized: "Checking this iPhone can translate…")
        case .downloading(let target):
            String(localized: "Downloading \(target.localizedName) to your iPhone… Only the first time. Then your captions are translated.")
        case .translating: String(localized: "Translating on your iPhone…")
        case .unsupported(let source, let target):
            String(localized: "This iPhone can’t translate \(source) to \(target.localizedName). You can write the translation yourself.")
        case .unknownSource: String(localized: "Pick the language spoken in Captions first.")
        case .needsDownload(let target): String(localized: "\(target.localizedName) isn’t on your iPhone yet. Download it once to translate.")
        case .failed: String(localized: "Couldn’t translate the captions. Try again.")
        }
    }
}
