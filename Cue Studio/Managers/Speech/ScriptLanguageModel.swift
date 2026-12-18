//
//  ScriptLanguageModel.swift
//  Cue Studio
//

import Foundation
import Speech
import Synchronization

/// A custom language model built from the script for the old recognizer (`DictationTranscriber`), so it expects the script's words.
/// Off by default: Debug turns it on with `CUE_SCRIPT_LANGUAGE_MODEL=1` (or `-cueScriptLanguageModel`) to measure it on a device, and
/// nothing in the product uses it until it is reviewed. Whatever goes wrong (no phrases, the export or the preparation failing or
/// taking longer than `timeout`), the recognizer opens as it does without it.
nonisolated struct ScriptLanguageModel: Sendable {
    typealias Preparer = @Sendable (_ script: String, _ locale: Locale, _ folder: URL) async throws -> SFSpeechLanguageModel.Configuration

    /// Longest wait before the recognizer opens without the model.
    var timeout: Duration = .seconds(4)
    var prepare: Preparer = { try await ScriptLanguageModel.build(script: $0, locale: $1, folder: $2) }
    var folder = URL.cachesDirectory.appending(path: "ScriptLanguageModel", directoryHint: .isDirectory)

    static var isEnabled: Bool {
        #if DEBUG
        let info = ProcessInfo.processInfo
        return info.environment["CUE_SCRIPT_LANGUAGE_MODEL"] == "1" || info.arguments.contains("-cueScriptLanguageModel")
        #else
        false
        #endif
    }

    /// The model for `script`, or nil to open the recognizer without one.
    func configuration(for script: String, locale: Locale) async -> SFSpeechLanguageModel.Configuration? {
        guard !ScriptLanguagePhrases.phrases(in: script).isEmpty else { return nil }
        let (prepare, folder, timeout) = (prepare, folder, timeout)
        let began = ContinuousClock.now
        // The preparation can't be cancelled (the system finishes it in the background), so the wait is a race, not a task group
        // that would wait for it anyway.
        let configuration = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechLanguageModel.Configuration?, Never>) in
            let once = Once(continuation)
            Task { once.resume(try? await prepare(script, locale, folder)) }
            Task {
                try? await Task.sleep(for: timeout)
                once.resume(nil)
            }
        }
        #if DEBUG
        let waited = began.duration(to: .now).components
        let seconds = Double(waited.seconds) + Double(waited.attoseconds) / 1e18
        print("CUE LM \(locale.identifier) \(configuration == nil ? "not used" : "ready") after \(String(format: "%.2f", seconds)) s")
        #endif
        return configuration
    }

    /// Exports the script's phrases and has the system compile them, next to the script's earlier model when it has one.
    static func build(script: String, locale: Locale, folder: URL) async throws -> SFSpeechLanguageModel.Configuration {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "\(key(of: script))-\(locale.identifier)"
        let asset = folder.appending(path: name + ".bin")
        let configuration = SFSpeechLanguageModel.Configuration(
            languageModel: folder.appending(path: name + ".lm"), vocabulary: folder.appending(path: name + ".vocab")
        )
        let data = SFCustomLanguageModelData(locale: locale, identifier: "studio.cue.script", version: "1")
        for phrase in ScriptLanguagePhrases.phrases(in: script) {
            data.insert(phraseCount: SFCustomLanguageModelData.PhraseCount(phrase: phrase.text, count: phrase.count))
        }
        try await data.export(to: asset)
        try await SFSpeechLanguageModel.prepareCustomLanguageModel(for: asset, configuration: configuration)
        return configuration
    }

    /// The same name for the same script on every launch (`hashValue` changes between launches), FNV-1a.
    static func key(of script: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in script.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100_0000_01b3
        }
        return String(hash, radix: 16)
    }

    /// Resumes the wait once: with the model, or with nil when the time is up.
    private final class Once: Sendable {
        private let continuation: Mutex<CheckedContinuation<SFSpeechLanguageModel.Configuration?, Never>?>

        init(_ continuation: CheckedContinuation<SFSpeechLanguageModel.Configuration?, Never>) {
            self.continuation = Mutex(continuation)
        }

        func resume(_ configuration: SFSpeechLanguageModel.Configuration?) {
            continuation.withLock { waiting in
                waiting?.resume(returning: configuration)
                waiting = nil
            }
        }
    }
}
