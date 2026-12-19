//
//  SpokenLanguageIdentifier.swift
//  Cue Studio
//

import AVFoundation
import Foundation

/// Which of a few likely languages a take without a script is spoken in, for captions and Clean Up, which would otherwise guess it
/// (`LanguageService.likelySpokenLanguages`: the Script Language or the iPhone's first language, then the rest). A few seconds of
/// speech are heard in each, and the language whose recognizer understood them wins (`SpokenLanguageJudge`); the first candidate,
/// what most takes are spoken in, keeps a near tie.
///
/// Nine of Cue's languages (Turkish, Arabic, Dutch…) are heard only by the system's dictation, which rates words on a scale of its
/// own. They are heard when none of the others understood, so a take in the iPhone's language costs nothing more. Until 1.0.2 they
/// were never judged, and a Turkish take on an iPhone in English got captions of English nonsense.
nonisolated struct SpokenLanguageIdentifier: Sendable {
    /// Seconds of speech heard in each language.
    static let sampleLength: TimeInterval = 10
    /// A stretch shorter than this says too little to be worth a second listen.
    static let shortestSecondSample: TimeInterval = 4

    var listener: any SpokenLanguageListening = RecognizerLanguageListener()

    /// The language among `candidates` the speech in `audio` is in. Where none was understood at the start (a song, a guest, a
    /// greeting in another language), a stretch from the middle is heard before saying so. Reports the download of a model it
    /// needs through `progress`. Throws `CancellationError` when cancelled.
    @concurrent
    func finding(
        in audio: URL, among candidates: [CueLanguage], progress: (@Sendable (CaptionProgress) -> Void)? = nil
    ) async throws -> SpokenLanguageFinding {
        guard !candidates.isEmpty, let spoken = try Self.spokenSpan(of: audio) else { return .unsure }
        let start = try Self.clip(of: audio, from: spoken.start - 0.2)
        defer { start.map(Self.discard) }
        guard let start else { return .unsure }
        let found = try await hearing(start, among: candidates, progress: progress).finding
        let middle = max(spoken.start + Self.sampleLength, (spoken.start + spoken.end) / 2)
        guard found == .notUnderstood, spoken.end - middle >= Self.shortestSecondSample,
              let later = try Self.clip(of: audio, from: middle) else { return found }
        defer { Self.discard(later) }
        let second = try await hearing(later, among: candidates, progress: progress)
        // Nothing heard further on says nothing more about the people who talked at the start.
        return second.finding == .unsure && !second.heardWords ? found : second.finding
    }

    /// What one stretch said, and whether the first language heard words in it. Not private for the replay of the scores heard on
    /// iPhones (`SpokenLanguageReplayTests`).
    func hearing(
        _ clip: URL, among candidates: [CueLanguage], progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> (finding: SpokenLanguageFinding, heardWords: Bool) {
        var own: SpokenLanguageScore?
        let finding = try await finding(inClip: clip, among: candidates, own: &own, progress: progress)
        return (finding, (own?.words ?? 0) >= SpokenLanguageJudge.minimumWords)
    }

    private func finding(
        inClip clip: URL, among candidates: [CueLanguage], own: inout SpokenLanguageScore?, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageFinding {
        let first = candidates[0]
        // Every candidate is about to take a place: none makes room for another.
        SpeechLocaleReservation.willUse(candidates.map(\.locale))
        var engines: [CueLanguage: SpeechEngine] = [:]
        for language in candidates { engines[language] = await listener.engine(for: language) }
        var scores: [CueLanguage: SpokenLanguageScore] = [:]
        var missing: [CueLanguage] = []
        let listen = { (language: CueLanguage, mayDownload: Bool) in
            try Task.checkCancellation()
            return try await score(of: clip, in: language, mayDownload: mayDownload, progress: progress)
        }
        let winner = { SpokenLanguageJudge.transcribed(scores, first: first) ?? SpokenLanguageJudge.dictated(scores, first: first) }

        // The first is the one captions would use anyway, so its model may be downloaded; the others, only when it isn't enough.
        scores[first] = try await listen(first, true)
        own = scores[first]
        let dictated = candidates.dropFirst().filter { engines[$0] == .dictation }
        // Dictation's languages understood as themselves leave nothing to compare but each other (Swedish and Norwegian).
        if engines[first] == .dictation, dictated.isEmpty, let found = SpokenLanguageJudge.dictated(scores, first: first) {
            return .spoken(found)
        }
        for language in candidates.dropFirst() where engines[language] == .transcriber {
            if let score = try await listen(language, false) { scores[language] = score } else { missing.append(language) }
        }
        if let found = SpokenLanguageJudge.transcribed(scores, first: first) { return .spoken(found) }
        for language in dictated {
            if let score = try await listen(language, false) { scores[language] = score } else { missing.append(language) }
        }
        if let found = winner() { return .spoken(found) }
        // Nobody understood yet, and a likely language's model isn't here (a new iPhone has few): it's worth the download now, the
        // creator's own languages first. The first language understood, if not well enough to win outright, keeps the take.
        if scores[first].map({ SpokenLanguageJudge.hasUnderstood($0, in: first) }) == true { return .spoken(first) }
        for language in candidates where missing.contains(language) {
            guard let score = try await listen(language, true) else { continue }
            scores[language] = score
            if let found = winner() { return .spoken(found) }
        }
        guard let heard = scores[first], SpokenLanguageJudge.asks(about: heard, in: first) else { return .unsure }
        return .notUnderstood
    }

    /// A language that fails to listen (its model won't load or download, the system's places are taken) can't be judged; only a
    /// stop goes up.
    private func score(
        of clip: URL, in language: CueLanguage, mayDownload: Bool, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> SpokenLanguageScore? {
        do {
            return try await listener.score(of: clip, in: language, mayDownload: mayDownload, progress: progress)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return nil
        }
    }

    // MARK: - The stretches heard

    private static func spokenSpan(of audio: URL) throws -> TimeSpan? {
        let interval = 0.05
        let levels = try AudioLevelReader.levels(of: audio, interval: interval)
        return TranscriptTimingCheck.spokenSpan(levels: levels, interval: interval, threshold: speechLevel(for: levels))
    }

    /// How loud speech has to be to be heard for its language: captions' level (`TranscriptTimingCheck.level(for:)`), or for a take
    /// recorded quietly, `quietUnderLoudest` under its loudest and never under `quietestSpeech`, as long as the take is
    /// `quietRange` over its noise. Two Japanese readings whose loudest moment was -53 and -46 dBFS, over a room at -120 and -88,
    /// were never heard (`.unsure`) and kept the iPhone's English; recordings of nothing (-106 to -120, one -71) still have no
    /// speech (Common Voice on the iPhone 15 Pro, 18/12/2026).
    static func speechLevel(for levels: [Float]) -> Float {
        let level = TranscriptTimingCheck.level(for: levels)
        let sorted = levels.sorted()
        guard let loudest = sorted.last, loudest - sorted[sorted.count / 10] >= quietRange else { return level }
        return min(level, max(quietestSpeech, loudest - quietUnderLoudest))
    }

    static let quietUnderLoudest: Float = 10
    static let quietestSpeech: Float = -65
    static let quietRange: Float = 20

    /// `sampleLength` seconds of `audio` from `start`, as a file of their own; nil when nothing is left there.
    static func clip(of audio: URL, from start: TimeInterval) throws -> URL? {
        let input = try AVAudioFile(forReading: audio)
        let format = input.processingFormat
        let first = AVAudioFramePosition(max(0, start) * format.sampleRate)
        let count = AVAudioFrameCount(max(0, min(Double(input.length - first), sampleLength * format.sampleRate)))
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return nil }
        input.framePosition = first
        let url = URL.temporaryDirectory.appending(path: "spoken-\(UUID().uuidString).caf")
        let output = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        // A read gives what it has at hand, not always all that was asked for.
        var left = count
        while left > 0, try input.readNext(into: buffer, frameCount: left) {
            try output.write(from: buffer)
            left -= min(left, buffer.frameLength)
        }
        guard left < count else {
            discard(url)
            return nil
        }
        return url
    }

    /// The first seconds of speech in `audio`; nil when there is no speech.
    static func clip(of audio: URL) throws -> URL? {
        guard let spoken = try spokenSpan(of: audio) else { return nil }
        return try clip(of: audio, from: spoken.start - 0.2)
    }

    private static func discard(_ clip: URL) {
        try? FileManager.default.removeItem(at: clip)
    }
}
