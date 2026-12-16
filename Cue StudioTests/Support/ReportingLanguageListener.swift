//
//  ReportingLanguageListener.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// The app's own listener, saying in the log what each language scored, for the device reports.
nonisolated struct ReportingLanguageListener: SpokenLanguageListening {
    let inner = RecognizerLanguageListener()

    func engine(for language: CueLanguage) async -> SpeechEngine? {
        await inner.engine(for: language)
    }

    func score(
        of clip: URL, in language: CueLanguage, mayDownload: Bool, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageScore? {
        do {
            let score = try await inner.score(of: clip, in: language, mayDownload: mayDownload, progress: progress)
            let written = score.map { " · \($0.engine) · written in \($0.writtenIn?.rawValue ?? "?")" } ?? ""
            print("SPOKEN   \(language.rawValue): " + (score.map { String(format: "%.2f · %d words", $0.confidence, $0.words) } ?? "not judged") + written)
            return score
        } catch {
            print("SPOKEN   \(language.rawValue): failed · \(error.localizedDescription)")
            throw error
        }
    }
}
