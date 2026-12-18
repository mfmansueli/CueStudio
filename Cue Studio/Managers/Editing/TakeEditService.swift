//
//  TakeEditService.swift
//  Cue Studio
//

import AVFoundation
import UIKit
import Foundation

/// Quick edit's media work with AVFoundation, Core Image and Speech, all on the device. The
/// original recording is only read, never changed.
@MainActor
@Observable
final class TakeEditService: TakeEditing {
    /// Audio-only copies, Studio Voice's treatments and levels: shared with the export, so trims and cuts (and the export
    /// after them) reuse them instead of treating the whole take again.
    private let sounds: RecordingSoundCache
    /// Which language a take without a script is spoken in.
    private let spokenLanguages: SpokenLanguageIdentifier
    /// The creator's names and terms: listened for as a take is heard, and their capitals written on whole words (`MyWordsSpelling`).
    private let myWords: MyWordsStoring

    init(
        sounds: RecordingSoundCache = .shared, spokenLanguages: SpokenLanguageIdentifier = SpokenLanguageIdentifier(),
        myWords: MyWordsStoring = MyWordsStore()
    ) {
        self.sounds = sounds
        self.spokenLanguages = spokenLanguages
        self.myWords = myWords
    }
    /// What was heard in a take, for captions and Clean Up, so it is transcribed once.
    private var transcripts: [TranscriptKey: TakeTranscript] = [:]
    /// The language each recording was found to be spoken in, among the candidates asked. Only an answer is kept: one that couldn't be
    /// told (a model that didn't download) is worth asking again.
    private var spoken: [SpokenKey: CueLanguage] = [:]

    private struct SpokenKey: Hashable {
        let audio: URL
        let candidates: [CueLanguage]
    }
    /// What Auto measured, per recording and stretch, so measuring the same clip twice is free.
    private var autoCorrections: [AutoKey: AutoCorrection] = [:]
    private var autoOrder: [AutoKey] = []
    private static let autoCorrectionLimit = 24

    private struct AutoKey: Hashable {
        let url: URL
        let spans: [TimeSpan]
    }

    func autoCorrection(forVideoAt url: URL, spans: [TimeSpan]) async throws -> AutoCorrection? {
        let key = AutoKey(url: url, spans: spans)
        if let cached = autoCorrections[key] { return cached }
        guard let measured = try await AutoAdjustAnalyzer.correction(forVideoAt: url, spans: spans) else { return nil }
        autoCorrections[key] = measured
        autoOrder.removeAll { $0 == key }
        autoOrder.append(key)
        while autoOrder.count > Self.autoCorrectionLimit { autoCorrections[autoOrder.removeFirst()] = nil }
        return measured
    }

    func sourceDuration(ofVideoAt url: URL) async throws -> TimeInterval {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { throw EditSourceError.missing }
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty else { throw EditSourceError.noVideo }
        let seconds = try await asset.load(.duration).seconds
        guard seconds.isFinite, seconds > 0 else { throw EditSourceError.noDuration }
        return seconds
    }

    func frameRate(ofVideoAt url: URL) async -> Double? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let rate = try? await track.load(.nominalFrameRate), rate > 0 else { return nil }
        return Double(rate)
    }

    func cleanUpFindings(
        forVideoAt url: URL, language: SpeechLanguageRequest, spokenAmong candidates: [CueLanguage], script: String
    ) async throws -> CleanUpFindings {
        let audio: URL
        do {
            audio = try await audioFile(for: url)
        } catch AudioTrackExtractor.ExtractError.noAudio {
            // Without sound there is nothing to find; that isn't a failure.
            return CleanUpFindings(suggestions: [])
        }
        let levels = try await Task.detached { try AudioLevelReader.levels(of: audio, interval: 0.05) }.value
        let pauses = SilenceDetector.pauses(levels: levels, interval: 0.05)
        // Without a speech model, or in a language nobody here understood, Clean Up still offers the pauses.
        let request = try await heardIn(language, audio: audio, among: candidates)
        let heard: TakeTranscript? = if let request { try? await transcript(of: audio, language: request) } else { nil }
        // Stopped while listening (Auto edit cancelled): the missing words aren't "none heard", so nothing is handed back to keep.
        try Task.checkCancellation()
        return CleanUpAnalyzer.findings(pauses: pauses, transcript: heard, script: script)
    }

    func captions(
        forVideoAt url: URL, script: String, language: SpeechLanguageRequest, spokenAmong candidates: [CueLanguage],
        progress: @escaping @Sendable (CaptionProgress) -> Void
    ) async throws -> CaptionOutcome {
        progress(.preparing)
        let audio: URL
        do {
            audio = try await audioFile(for: url)
        } catch AudioTrackExtractor.ExtractError.noAudio {
            return .noAudio
        }
        if !candidates.isEmpty { progress(.findingLanguage) }
        // Nothing is written in a language that isn't the one spoken: the creator says which it is.
        guard let request = try await heardIn(language, audio: audio, among: candidates, progress: progress) else {
            return .unavailable(.unknownLanguage)
        }
        let heard: TakeTranscript
        do {
            heard = try await transcript(of: audio, language: request, script: script, progress: progress)
        } catch let reason as SpeechUnavailableReason {
            return .unavailable(reason)
        }
        let words = heard.words.map { CaptionWord(text: $0.text, start: $0.start, end: $0.end, isEstimated: $0.isEstimated) }
        // A recognizer that understood nothing can still write punctuation.
        guard words.contains(where: { $0.text.contains { $0.isLetter || $0.isNumber } }) else { return .noSpeech }
        let language = CueLanguage.matching(languageCode: heard.languageCode)
        let myWords = myWords.words.words
        let cues = await Task.detached { CaptionBuilder.captions(heard: words, script: script, language: language, myWords: myWords) }.value
        try Task.checkCancellation()
        return .captions(
            cues,
            transcript: CaptionTranscript(
                words: words, languageCode: heard.languageCode, unheardLanguages: heard.unheardLanguages.isEmpty ? nil : heard.unheardLanguages
            )
        )
    }

    func previewItem(forVideoAt url: URL, edit: TakeEdit, purpose: EditRenderPurpose) async throws -> AVPlayerItem {
        let composition = try await EditRenderRequest.prepare(source: url, edit: edit, purpose: purpose, sounds: sounds).build()
        let item = AVPlayerItem(asset: composition.asset)
        item.videoComposition = composition.videoComposition
        item.audioMix = composition.audioMix
        // Sped-up or slowed-down pieces keep the voice's pitch.
        item.audioTimePitchAlgorithm = .spectral
        return item
    }

    func mixPeak(forVideoAt url: URL, edit: TakeEdit) async throws -> Float? {
        let purpose = EditRenderPurpose.export(burnsInCaptions: false, shortSide: nil, frameRate: nil)
        let composition = try await EditRenderRequest.prepare(source: url, edit: edit, purpose: purpose, sounds: sounds).build()
        return try await Mixdown.peak(of: composition)
    }

    func coverImage(_ cover: VideoCover, forVideoAt url: URL, edit: TakeEdit) async -> Data? {
        let image = await CoverRenderer.image(for: cover, videoURL: url, edit: edit)
        return image?.jpegData(compressionQuality: 0.92)
    }

    func stillClip(ofVideoAt url: URL, at time: TimeInterval, length: TimeInterval) async throws -> String {
        try await StillClipWriter.write(frameOf: url, at: time, length: length)
    }

    func extractSound(_ request: SoundExtraction) async throws -> ExtractedSound {
        var file = request.videoURL
        // What the clip sounds like in the edit: Studio Voice's treatment (and the leveling between recordings), the same file
        // the preview and the export play.
        if let treatment = request.treatment {
            let treated = try await RecordingSounds.prepare(for: treatment.edit, takeURL: treatment.takeURL, cache: sounds)
            if let sound = treated.file(for: treatment.recording) { file = sound }
        }
        var span = request.span
        // The clip's voice effect over its stretch, then its speed, as the composition plays it (`EditedComposition.effectSounds`):
        // the clip is muted after, so an effect left behind would be heard nowhere. One that can't be made comes out as recorded,
        // as it plays.
        if let setting = request.voiceEffect {
            do {
                file = try await VoiceEffectRenderer.render(file: file, span: span, setting: setting, clip: "extracted")
                span = TimeSpan(start: 0, end: span.duration)
            } catch is CancellationError {
                throw CancellationError()
            } catch {}
        }
        return try await SoundExtractor.write(
            from: file, span: span, speed: request.speed, keepsPitch: request.keepsPitch, curve: request.curve
        )
    }

    func matchedOriginalVolume(forVideoAt url: URL, edit: TakeEdit) async -> Double? {
        guard let treated = try? await processedAudio(for: url, edit: edit),
              let untreated = try? await audioFile(for: url) else { return nil }
        let levels = await Task.detached {
            (try? SpeechLoudness.level(ofAudio: treated), try? SpeechLoudness.level(ofAudio: untreated))
        }.value
        guard let target = levels.0 ?? nil, let level = levels.1 ?? nil else { return nil }
        return min(SpeechLoudness.volume(matching: level, to: target), 4)
    }

    /// The Voice tool's changes to the take's sound rendered to a file, or nil when the sound is untouched or the take
    /// has none.
    func processedAudio(for url: URL, edit: TakeEdit) async throws -> URL? {
        let processing = edit.voiceProcessing
        guard processing.isNeeded else { return nil }
        return try await sounds.treated(url, processing: processing)
    }

    /// What the recording is heard in: `language`, or the one of `candidates` it turns out to be spoken in (found once per recording
    /// and list); nil when people talk in it and none of them understood.
    private func heardIn(
        _ language: SpeechLanguageRequest, audio: URL, among candidates: [CueLanguage],
        progress: (@Sendable (CaptionProgress) -> Void)? = nil
    ) async throws -> SpeechLanguageRequest? {
        guard !candidates.isEmpty else { return language }
        let key = SpokenKey(audio: audio, candidates: candidates)
        if let found = spoken[key] { return language.hearing(found) }
        switch try await spokenLanguages.finding(in: audio, among: candidates, progress: progress) {
        case .spoken(let found):
            spoken[key] = found
            return language.hearing(found)
        case .unsure: return language
        case .notUnderstood: return nil
        }
    }

    func spokenWords(ofVideoAt url: URL, language: SpeechLanguageRequest, script: String) async -> [CaptionWord]? {
        guard let audio = try? await audioFile(for: url),
              let heard = try? await transcript(of: audio, language: language, script: script) else { return nil }
        let words = heard.words.map { CaptionWord(text: $0.text, start: $0.start, end: $0.end, isEstimated: $0.isEstimated) }
        return words.isEmpty ? nil : words
    }

    func prepareJoins(forVideoAt url: URL, edit: TakeEdit) async {
        await JoinPreparation.prepare(edit, take: url, picker: PauseCutPicker(), morphs: VideoExportService.deviceMorphCuts)
    }

    // MARK: - Files

    /// The recording's sound on its own; throws `AudioTrackExtractor.ExtractError.noAudio` when it has none.
    private func audioFile(for url: URL) async throws -> URL {
        guard let audio = try await sounds.audio(of: url) else { throw AudioTrackExtractor.ExtractError.noAudio }
        return audio
    }

    /// - Parameter script: what was read, so the words come back in the same letters (Hindi).
    /// Throws `SpeechUnavailableReason` when no model can listen in the language.
    private func transcript(
        of audio: URL, language: SpeechLanguageRequest, script: String = "",
        progress: (@Sendable (CaptionProgress) -> Void)? = nil
    ) async throws -> TakeTranscript {
        let myWords = myWords.words.words
        let key = TranscriptKey(audio: audio, language: language, script: script, myWords: myWords)
        if let cached = transcripts[key] { return cached }
        let heard = try await CaptionTranscriber.transcript(in: audio, language: language, script: script, myWords: myWords, progress: progress)
        // One with a language missing (its model didn't download) is worth listening to again.
        if heard.unheardLanguages.isEmpty { transcripts[key] = heard }
        return heard
    }

    /// The language the take is heard in (the Voice Following language, or the script's), and the words it listens for: a word
    /// added to My words makes the take heard again.
    private struct TranscriptKey: Hashable {
        let audio: URL
        let language: SpeechLanguageRequest
        let script: String
        let myWords: [String]
    }
}
