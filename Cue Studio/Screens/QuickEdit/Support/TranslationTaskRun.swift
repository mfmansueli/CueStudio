//
//  TranslationTaskRun.swift
//  Cue Studio
//

import Foundation
import Translation

/// What the system's translation task is given for each request. The task only runs for a configuration unlike the last one it ran, even
/// with none in between, and two new ones for the same languages are equal: asked for again (after Undo, Stop, a failure, a download
/// closed), the same language never started and "Translating on your iPhone…" stayed for good (measured on an iPhone 15 Pro,
/// `CaptionTranslationDeviceUITests`, 16/12/2026). So each one is remembered after it ends, and asking for its languages again gives a
/// new version of it.
struct TranslationTaskRun: Equatable {
    /// The task's configuration now; nil (nothing is asked for) stops what runs.
    private(set) var configuration: TranslationSession.Configuration?
    /// The last one given for each pair of languages.
    private var given: [TranslationSession.Configuration] = []

    mutating func ask(for request: TranslationRequest?) {
        guard let request else {
            configuration = nil
            return
        }
        var wanted = TranslationSession.Configuration(source: request.source, target: request.target.locale.language)
        if let index = given.firstIndex(where: { $0.source == wanted.source && $0.target == wanted.target }) {
            given[index].invalidate()
            wanted = given[index]
        } else {
            given.append(wanted)
        }
        configuration = wanted
    }
}
