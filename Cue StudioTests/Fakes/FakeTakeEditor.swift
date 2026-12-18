//
//  FakeTakeEditor.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
@testable import Cue_Studio

@MainActor
final class FakeTakeEditor: TakeEditing {
    /// Nil: the recording is missing.
    var duration: TimeInterval? = 64
    /// The length of one file, when a test needs recordings of different lengths.
    var durations: [URL: TimeInterval] = [:]
    /// Files that are gone.
    var missing: Set<URL> = []
    /// Runs while a file's length is read (the call is suspended): what the creator does meanwhile.
    var whileReadingLength: (() -> Void)?
    /// Frames per second the file reports; nil when it doesn't say.
    var nominalFrameRate: Double? = 30
    var silences: [TimeSpan] = [TimeSpan(start: 10, end: 12), TimeSpan(start: 30, end: 31)]
    /// The words heard in each recording, for the pieces of a take (`spokenWords`); none: nothing heard.
    var spoken: [URL: [CaptionWord]] = [:]
    /// The edits whose cuts were decided ahead of the export (`prepareJoins`), in order.
    var preparedJoins: [TakeEdit] = []
    /// What the transcript heard; nil when no speech model could listen.
    var transcript: TakeTranscript?
    /// The take's sound can't be read.
    var cleanUpFails = false
    /// The language Clean Up listened in.
    private(set) var cleanUpLanguage: SpeechLanguageRequest?
    /// The lines heard, with their words.
    var captions: [CaptionCue] = [
        CaptionCue(words: [
            CaptionWord(text: "Okay,", start: 0, end: 0.3),
            CaptionWord(text: "real", start: 0.35, end: 0.6),
            CaptionWord(text: "talk.", start: 0.65, end: 1),
        ]),
    ]
    /// How listening ends; nil gives `captions`.
    var captionOutcome: CaptionOutcome?
    /// How listening to a montage's other recordings ends; nil gives what the first one did.
    var captionOutcomeOfOthers: CaptionOutcome?
    /// Where listening goes, reported in order before it ends.
    var captionProgress: [CaptionProgress] = [.preparing, .transcribing(0.5)]
    /// How long listening takes, so a test can stop it halfway.
    var captionDelay: Duration?
    /// Runs while the captions are being made (the call is suspended): what the creator does meanwhile.
    var whileCaptioning: (() -> Void)?
    /// Listening fails (the sound can't be read).
    var captionFails = false
    private(set) var captionScript: String?
    private(set) var captionLanguage: SpeechLanguageRequest?
    /// The likely languages the last captions were asked to choose among.
    private(set) var captionCandidates: [CueLanguage] = []
    private(set) var captionRequests = 0
    /// The recordings captions listened to, in order.
    private(set) var captionVideos: [URL] = []

    /// The script Clean Up read the language from, when it was left to detect it.
    var cleanUpScript: String? {
        if case .detect(let text, _) = cleanUpLanguage { text } else { nil }
    }

    /// What Auto measured; nil when no frame could be read.
    var autoResult: AutoCorrection? = FakeTakeEditor.measuredCorrection
    /// Measuring takes this long, so a test can change the selection meanwhile.
    var autoDelay: Duration?
    var autoFails = false
    /// Runs while Auto measures (the call is suspended): what the creator does meanwhile.
    var whileMeasuring: (() -> Void)?
    private(set) var autoRequests = 0
    private(set) var autoSpans: [TimeSpan] = []

    /// A correction that brightens the shadows and lifts the colors a little.
    nonisolated static var measuredCorrection: AutoCorrection {
        var correction = AutoCorrection()
        correction.vibrance = 0.3
        correction.shadows = 0.3
        correction.highlights = 0.9
        correction.tone = AutoCorrection.neutralTone.map { AutoCorrection.Point(x: $0.x, y: $0.y + ($0.y == 0 || $0.y == 1 ? 0 : 0.04)) }
        return correction
    }

    func autoCorrection(forVideoAt url: URL, spans: [TimeSpan]) async throws -> AutoCorrection? {
        autoRequests += 1
        autoSpans = spans
        if let autoDelay { try await Task.sleep(for: autoDelay) }
        if let whileMeasuring {
            await Task.yield()
            whileMeasuring()
        }
        if autoFails { throw EditSourceError.noDuration }
        return autoResult
    }

    func sourceDuration(ofVideoAt url: URL) async throws -> TimeInterval {
        if let whileReadingLength {
            await Task.yield()
            whileReadingLength()
        }
        guard let duration = durations[url] ?? duration, !missing.contains(url) else { throw EditSourceError.missing }
        return duration
    }

    func frameRate(ofVideoAt url: URL) async -> Double? {
        nominalFrameRate
    }

    /// The recordings Clean Up listened to, in order.
    private(set) var cleanUpVideos: [URL] = []
    /// A recording Clean Up can't listen to.
    var cleanUpFailsFor: URL?

    /// The script and language each recording was heard with, by its file.
    private(set) var cleanUpScripts: [URL: String] = [:]
    private(set) var cleanUpCandidates: [URL: [CueLanguage]] = [:]
    private(set) var cleanUpLanguages: [URL: SpeechLanguageRequest] = [:]
    /// What the silence level heard in a recording, when a test says (a noisy room, D16); the others are heard clearly: `silences`.
    var pauseDetections: [URL: PauseDetection] = [:]
    /// How long Clean Up listens, so a test can stop it halfway.
    var cleanUpDelay: Duration?
    /// Stopped halfway, Clean Up throws `CancellationError`; otherwise it hands back what it had heard by then, the pauses without
    /// the words, as the real service did before it rethrew the stop (QA hunt 15/12/2026).
    var cleanUpStopThrows = false
    /// Clean Up listens until the test sends a value (or finishes) here, so a test knows it's still listening.
    var cleanUpHold: AsyncStream<Void>?

    func cleanUpFindings(
        forVideoAt url: URL, language: SpeechLanguageRequest, spokenAmong candidates: [CueLanguage], script: String
    ) async throws -> CleanUpFindings {
        cleanUpCandidates[url] = candidates
        guard !cleanUpFails, url != cleanUpFailsFor else { throw EditSourceError.noDuration }
        cleanUpVideos.append(url)
        cleanUpLanguage = language
        cleanUpScripts[url] = script
        cleanUpLanguages[url] = language
        if let cleanUpHold {
            for await _ in cleanUpHold { break }
        }
        if let cleanUpDelay {
            do {
                try await Task.sleep(for: cleanUpDelay)
            } catch {
                if cleanUpStopThrows { throw error }
                return CleanUpFindings(
                    suggestions: CleanUpAnalyzer.suggestions(silences: silences, transcript: nil, script: script), hearing: CleanUpHearing(wordsLanguage: nil)
                )
            }
        }
        guard let detection = pauseDetections[url] else {
            return CleanUpFindings(
                suggestions: CleanUpAnalyzer.suggestions(silences: silences, transcript: transcript, script: script),
                hearing: CleanUpHearing(wordsLanguage: transcript?.spokenLanguage)
            )
        }
        return CleanUpAnalyzer.findings(pauses: detection, transcript: transcript, script: script)
    }

    func captions(
        forVideoAt url: URL, script: String, language: SpeechLanguageRequest, spokenAmong candidates: [CueLanguage],
        progress: @escaping @Sendable (CaptionProgress) -> Void
    ) async throws -> CaptionOutcome {
        captionScript = script
        captionLanguage = language
        captionCandidates = candidates
        captionRequests += 1
        captionVideos.append(url)
        for step in captionProgress { progress(step) }
        if let captionDelay { try await Task.sleep(for: captionDelay) }
        if let whileCaptioning {
            await Task.yield()
            whileCaptioning()
        }
        if captionFails { throw EditSourceError.noDuration }
        if captionRequests > 1, let captionOutcomeOfOthers { return captionOutcomeOfOthers }
        return captionOutcome ?? .captions(captions, transcript: CaptionTranscript(words: captions.flatMap(\.words), languageCode: "en"))
    }

    func previewItem(forVideoAt url: URL, edit: TakeEdit, purpose: EditRenderPurpose) async throws -> AVPlayerItem {
        AVPlayerItem(url: url)
    }

    /// What `mixPeak` hands back, and how many times it was asked.
    var mixPeak: Float?
    private(set) var mixPeakRequests = 0

    func mixPeak(forVideoAt url: URL, edit: TakeEdit) async throws -> Float? {
        mixPeakRequests += 1
        return mixPeak
    }

    /// What `matchedOriginalVolume` hands back.
    var matchedVolume: Double? = 1.4
    private(set) var matchRequests = 0

    func matchedOriginalVolume(forVideoAt url: URL, edit: TakeEdit) async -> Double? {
        matchRequests += 1
        return matchedVolume
    }

    /// What `coverImage` hands back; nil when the picture can't be read.
    var coverData: Data? = Data([0xFF, 0xD8, 0xFF])
    private(set) var drawnCovers: [VideoCover] = []

    func coverImage(_ cover: VideoCover, forVideoAt url: URL, edit: TakeEdit) async -> Data? {
        drawnCovers.append(cover)
        return coverData
    }

    /// Freeze frames asked for: the recording and the moment.
    var stillClips: [(url: URL, time: TimeInterval, length: TimeInterval)] = []
    var stillClipFails = false
    /// What the creator does while the frame is being made (the call suspends first, as the real one does for ~2 s in 4K).
    var whileFreezing: (() -> Void)?

    func stillClip(ofVideoAt url: URL, at time: TimeInterval, length: TimeInterval) async throws -> String {
        stillClips.append((url, time, length))
        if let whileFreezing {
            await Task.yield()
            whileFreezing()
        }
        if stillClipFails { throw CocoaError(.fileReadCorruptFile) }
        return "still-\(stillClips.count).mov"
    }

    /// Sounds asked of Extract audio, in order.
    private(set) var extractions: [SoundExtraction] = []
    /// The recording has no sound.
    var extractionHasNoSound = false
    /// What the creator does while the sound is being written (the call suspends first, as the real one does).
    var whileExtracting: (() -> Void)?

    func spokenWords(ofVideoAt url: URL, language: SpeechLanguageRequest, script: String) async -> [CaptionWord]? {
        spoken[url]
    }

    func prepareJoins(forVideoAt url: URL, edit: TakeEdit) async {
        preparedJoins.append(edit)
    }

    func extractSound(_ request: SoundExtraction) async throws -> ExtractedSound {
        extractions.append(request)
        if let whileExtracting {
            await Task.yield()
            whileExtracting()
        }
        if extractionHasNoSound { throw AudioTrackExtractor.ExtractError.noAudio }
        let duration = request.curve?.editedLength(sourceLength: request.span.duration) ?? request.span.duration / request.speed
        return ExtractedSound(fileName: "sound-\(extractions.count).m4a", duration: duration)
    }
}
