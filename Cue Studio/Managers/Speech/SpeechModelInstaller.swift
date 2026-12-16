//
//  SpeechModelInstaller.swift
//  Cue Studio
//

import Foundation
import Speech

/// Puts a language's speech model on the device (the system's own download), saying how far it is. Its language takes its place
/// first (`SpeechLocaleReservation`): a model without one reads as not on the device.
nonisolated enum SpeechModelInstaller {
    /// Whether `module`'s model is on the device now. False when it isn't and it may not be downloaded; throws when the download
    /// fails (no connection, no room), and `CancellationError` when the task is cancelled.
    static func install(
        _ module: any SpeechModule, mayDownload: Bool = true, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> Bool {
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) else {
            try Task.checkCancellation()
            return true
        }
        guard mayDownload else { return false }
        progress?(.downloading(nil))
        let watcher = Task {
            // The system's download reports its own progress; read it while it runs.
            while !Task.isCancelled {
                progress?(.downloading(request.progress.fractionCompleted))
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        defer { watcher.cancel() }
        try await request.downloadAndInstall()
        try Task.checkCancellation()
        return true
    }
}
