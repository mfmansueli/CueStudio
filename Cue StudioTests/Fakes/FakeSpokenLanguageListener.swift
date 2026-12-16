//
//  FakeSpokenLanguageListener.swift
//  Cue StudioTests
//

import Foundation
import os
@testable import Cue_Studio

/// Rates each language from a table (nil: this iPhone can't judge it), as an iPhone hears them (the nine dictation languages by
/// dictation), saying which it was asked for and whether it could download.
final class FakeSpokenLanguageListener: SpokenLanguageListening, @unchecked Sendable {
    /// What `SpeechTranscriber` doesn't hear on an iPhone.
    static let dictated: Set<CueLanguage> = [.turkish, .indonesian, .arabic, .thai, .vietnamese, .dutch, .swedish, .danish, .norwegian]

    private let scores: [CueLanguage: SpokenLanguageScore]
    /// What each language scores in a later stretch of the take; its first scores again where it has none.
    private let laterScores: [CueLanguage: SpokenLanguageScore]
    /// Languages that fail to listen (as when the system's few places for languages are taken).
    private let failing: Set<CueLanguage>
    /// Languages whose model isn't on this iPhone: judged only once they may download it.
    private let notHere: Set<CueLanguage>
    private let state = OSAllocatedUnfairLock(initialState: State())

    private struct State {
        var calls: [(CueLanguage, Bool)] = []
        var clips: [URL] = []
    }

    init(
        _ scores: [CueLanguage: SpokenLanguageScore], later: [CueLanguage: SpokenLanguageScore] = [:], failing: Set<CueLanguage> = [],
        notHere: Set<CueLanguage> = []
    ) {
        self.scores = scores
        laterScores = later
        self.failing = failing
        self.notHere = notHere
    }

    /// Each call: the language and whether its model could be downloaded.
    var calls: [(CueLanguage, Bool)] { state.withLock { $0.calls } }
    /// How many stretches of the take were heard.
    var stretches: Int { state.withLock { $0.clips.count } }

    func engine(for language: CueLanguage) async -> SpeechEngine? {
        Self.dictated.contains(language) ? .dictation : .transcriber
    }

    func score(
        of clip: URL, in language: CueLanguage, mayDownload: Bool, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageScore? {
        let isLater = state.withLock { state in
            state.calls.append((language, mayDownload))
            if !state.clips.contains(clip) { state.clips.append(clip) }
            return state.clips.first != clip
        }
        if failing.contains(language) { throw CocoaError(.featureUnsupported) }
        if notHere.contains(language) {
            guard mayDownload else { return nil }
            progress?(.downloading(0))
        }
        return (isLater ? laterScores[language] : nil) ?? scores[language]
    }
}
