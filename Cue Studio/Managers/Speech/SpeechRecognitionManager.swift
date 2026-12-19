//
//  SpeechRecognitionManager.swift
//  Cue Studio
//

import AVFAudio
import os
import Speech
import Synchronization

/// Voice follow's ears: on-device transcription with the Speech framework (`SpeechAnalyzer`), in the
/// language Voice Following listens for (Settings › Language & Region, or the script's). Nothing
/// leaves the device and nothing is paid per use.
///
/// `SpeechTranscriber` recognizes every language it supports here, exactly as it always has;
/// `DictationTranscriber`, from the same framework, takes the languages (and devices) it doesn't.
/// The first time a language is used its model may need a download, of that language only, and
/// the prompter says so while it runs; until it's ready, Voice follow falls back to the microphone
/// level. The model is kept only while in use: keeping it loaded after a stop was
/// measured on an iPhone 18 Pro Max and restarted no faster (the system keeps it warm), so the
/// original retention stays.
@MainActor
@Observable
final class SpeechRecognitionManager: SpeechTranscribing {
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    /// Bumped by every start and stop, so a start still waiting on a download backs out when
    /// something newer happened meanwhile.
    private var generation = 0
    /// Bumped by `discardHeard`; the transcript being read starts over when it sees a new one.
    private let transcriptEpoch = Epoch()
    /// Counts the audio fed to the recognizer, so `discardHeard` knows where the recognizer's clock is (`HeardTranscript`).
    private var feed: AudioFeed?

    private let resolver: SpeechLocaleResolver
    private let use: SpeechUse
    private var downloads = DownloadCooldown()
    /// The creator's names and terms, listened for after the script's (`RecognitionHints`).
    private let myWords: MyWordsStoring

    /// Leaves out what is reported late about the audio before `discardHeard` (`HeardTranscript`); off only to measure it on a device.
    private let cutsAtJumps: Bool
    /// The script as a language model for dictation, only while it is measured (`ScriptLanguageModel.isEnabled`).
    private let scriptLanguageModel: ScriptLanguageModel?

    init(
        catalog: SpeechLocaleCatalog = AppleSpeechLocaleCatalog(), use: SpeechUse = .following, myWords: MyWordsStoring = MyWordsStore(),
        cutsAtJumps: Bool = true, scriptLanguageModel: ScriptLanguageModel? = ScriptLanguageModel.isEnabled ? ScriptLanguageModel() : nil
    ) {
        resolver = SpeechLocaleResolver(catalog: catalog)
        self.use = use
        self.myWords = myWords
        self.cutsAtJumps = cutsAtJumps
        self.scriptLanguageModel = scriptLanguageModel
    }

    func start(
        script: String, language: SpeechLanguageRequest, preparation: @escaping (SpeechPreparation) -> Void
    ) async -> SpeechStartResult {
        stop()
        let current = generation
        preparation(.preparing)
        let route: SpeechRoute
        switch await resolver.resolve(language, scriptText: SpeechLocaleResolver.writing(of: script, for: language)) {
        case .success(let resolved): route = resolved
        case .failure(let reason): return current == generation ? .unavailable(reason) : .cancelled
        }
        var languageModel: SFSpeechLanguageModel.Configuration?
        if route.engine == .dictation, let scriptLanguageModel {
            languageModel = await scriptLanguageModel.configuration(for: script, locale: route.locale)
            guard current == generation else { return .cancelled }
        }
        do {
            return try await RecognizerLimit.waitingForRoom(attempts: 6) {
                try await open(route, script: script, current: current, languageModel: languageModel, preparation: preparation)
            }
        } catch {
            if error is CancellationError { return .cancelled }
            return current == generation ? .unavailable(.couldNotStart) : .cancelled
        }
    }

    /// Opens the recognizer for `route`. Only the system's refusal of one more recognizer is thrown (`RecognizerLimit`).
    private func open(
        _ route: SpeechRoute, script: String, current: Int, languageModel: SFSpeechLanguageModel.Configuration? = nil,
        preparation: @escaping (SpeechPreparation) -> Void
    ) async throws -> SpeechStartResult {
        guard current == generation else { return .cancelled }
        let module = Self.module(for: route, languageModel: languageModel)
        let modules: [any SpeechModule] = [module.speechModule]
        // What is open while starting, so a failure at any step lets go of it (never a recognizer left running).
        var opening: (analyzer: SpeechAnalyzer, input: AsyncStream<AnalyzerInput>.Continuation?)?
        do {
            await SpeechLocaleReservation.reserve(route.locale)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) {
                guard current == generation else { return .cancelled }
                // A download that just failed (no internet) isn't asked again at once: the prompter says so and keeps scrolling.
                guard !downloads.isCoolingDown(route.locale) else { return .unavailable(.needsDownload(route.language)) }
                guard await download(request, of: route.language, preparation: preparation) else {
                    downloads.failed(route.locale)
                    return current == generation ? .unavailable(.needsDownload(route.language)) : .cancelled
                }
                guard current == generation else { return .cancelled }
                preparation(.preparing)
            }
            let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: modules)
            guard current == generation else { return .cancelled }
            // Installed but unable to take audio: the model can't run here (the simulator).
            guard let format else { return .unavailable(.noRecognition) }
            let analyzer = SpeechAnalyzer(modules: modules, options: SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .whileInUse))
            opening = (analyzer, nil)
            let context = AnalysisContext()
            context.contextualStrings[.general] = Self.hints(in: script, myWords: myWords.words.words)
            try? await analyzer.setContext(context)
            try await analyzer.prepareToAnalyze(in: format)
            let (inputs, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
            opening = (analyzer, input)
            try await analyzer.start(inputSequence: inputs)
            guard current == generation else {
                input.finish()
                await analyzer.cancelAndFinishNow()
                return .cancelled
            }
            self.analyzer = analyzer
            self.input = input
            // When a voice was heard, on the same clock as the recognizer's timings: this recognition's own.
            let voice = HeardVoice()
            let transcripts = listen(to: module, voice: voice)
            let feed = AudioFeed(analyzerFormat: format, input: input, voice: voice)
            self.feed = feed
            #if DEBUG
            Self.traceLine("CUE SPEECH listening \(route.engine) \(route.locale.identifier)")
            #endif
            return .listening(SpeechTranscription(audio: { feed.append($0) }, transcripts: transcripts), route)
        } catch {
            #if DEBUG
            Logger(subsystem: "studio.cue", category: "VoiceFollowing").error("Recognition couldn't start: \(error, privacy: .public)")
            Self.traceLine("CUE SPEECH couldn't start: \(error)")
            #endif
            opening?.input?.finish()
            if let opening { await opening.analyzer.cancelAndFinishNow() }
            if RecognizerLimit.isReached(error) { throw error }
            if error is CancellationError { return .cancelled }
            // Refused with the script's model: opened as it always is.
            if languageModel != nil, current == generation {
                return try await open(route, script: script, current: current, preparation: preparation)
            }
            return current == generation ? .unavailable(.couldNotStart) : .cancelled
        }
    }

    func stop() {
        #if DEBUG
        if analyzer != nil { Self.traceLine("CUE SPEECH stop") }
        #endif
        generation += 1
        input?.finish()
        input = nil
        feed = nil
        resultsTask?.cancel()
        resultsTask = nil
        if let analyzer {
            Task { await analyzer.cancelAndFinishNow() }
        }
        analyzer = nil
    }

    /// Stops listening and lets the recognizer say what it heard in the last words before it
    /// closes, so the transcript ends up whole (the words still being worked out are finalized).
    /// Returns when the transcript stream has ended. Dictation uses it; Voice Following just stops.
    func finish() async {
        generation += 1
        input?.finish()
        input = nil
        feed = nil
        let results = resultsTask
        resultsTask = nil
        guard let analyzer else {
            results?.cancel()
            return
        }
        self.analyzer = nil
        do {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            results?.cancel()
            await analyzer.cancelAndFinishNow()
        }
        await results?.value
    }

    func discardHeard() {
        transcriptEpoch.advance(cutoff: feed?.fedSeconds ?? 0)
    }

    // MARK: - Recognizers

    /// The recognizer for a route, with Voice Following's options: words as they're being said
    /// (volatile), finalized quickly.
    private enum Module {
        case transcriber(SpeechTranscriber)
        case dictation(DictationTranscriber)

        var speechModule: any SpeechModule {
            switch self {
            case .transcriber(let transcriber): transcriber
            case .dictation(let dictation): dictation
            }
        }
    }

    private static func module(for route: SpeechRoute, languageModel: SFSpeechLanguageModel.Configuration?) -> Module {
        switch route.engine {
        case .transcriber:
            .transcriber(SpeechTranscriber(
                locale: route.locale,
                transcriptionOptions: [],
                reportingOptions: [.volatileResults, .fastResults],
                attributeOptions: [.audioTimeRange]
            ))
        case .dictation:
            .dictation(DictationTranscriber(
                locale: route.locale,
                contentHints: languageModel.map { [.customizedLanguage(modelConfiguration: $0)] } ?? [],
                transcriptionOptions: [],
                reportingOptions: [.volatileResults, .frequentFinalization],
                attributeOptions: [.audioTimeRange]
            ))
        }
    }

    /// Finalized text plus the words still being recognized, as one running transcript.
    private func listen(to module: Module, voice: HeardVoice) -> AsyncStream<String> {
        let (transcripts, output) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let use = use
        let transcriptEpoch = transcriptEpoch
        let cutsAtJumps = cutsAtJumps
        resultsTask = Task {
            var transcript = HeardTranscript(use: use, cutsAtJumps: cutsAtJumps)
            func heard(_ text: AttributedString, isFinal: Bool) {
                let (epoch, cutoff) = transcriptEpoch.current
                let pieces = Self.pieces(of: text)
                let heardVoice = voice.current
                let now = transcript.heard(pieces, isFinal: isFinal, epoch: epoch, cutoff: cutoff, voice: heardVoice)
                output.yield(now)
                #if DEBUG
                Self.trace(pieces, isFinal: isFinal, epoch: epoch, cutoff: cutoff, dropped: transcript.lastDropped, heard: now, voice: heardVoice)
                #endif
            }
            do {
                switch module {
                case .transcriber(let transcriber):
                    for try await result in transcriber.results {
                        heard(result.text, isFinal: result.isFinal)
                    }
                case .dictation(let dictation):
                    for try await result in dictation.results {
                        heard(result.text, isFinal: result.isFinal)
                    }
                }
            } catch {
                // Cancelled or failed: the stream ends, and Voice follow falls back to the level.
                #if DEBUG
                Logger(subsystem: "studio.cue", category: "VoiceFollowing").error("Recognition ended: \(error, privacy: .public)")
                Self.traceLine("CUE SPEECH ended: \(error)")
                #endif
            }
            #if DEBUG
            Self.traceLine("CUE SPEECH results finished")
            #endif
            output.finish()
        }
        return transcripts
    }

    #if DEBUG
    /// Device tests (`CUE_SPEECH_TRACE`): each result, when its pieces were said and what the cut left out.
    private nonisolated static let traces = ProcessInfo.processInfo.environment["CUE_SPEECH_TRACE"] != nil

    private nonisolated static func traceLine(_ line: String) {
        guard traces else { return }
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    private nonisolated static func trace(
        _ pieces: [HeardTranscript.Piece], isFinal: Bool, epoch: Int, cutoff: Double, dropped: Int, heard: String, voice: VoicedStretches
    ) {
        guard traces else { return }
        let voiced = voice.stretches.suffix(4).map { String(format: "%.2f-%.2f", $0.lowerBound, $0.upperBound) }.joined(separator: " ")
        let first = pieces.first?.start.map { String(format: "%.2f", $0) } ?? "-"
        let last = pieces.last?.end.map { String(format: "%.2f", $0) } ?? "-"
        let timed = pieces.filter { $0.start != nil }.count
        let said = pieces.map { piece in
            let times = piece.start.map { String(format: "%.2f", $0) } ?? "-"
            return "[\(times)]\(piece.text)"
        }.joined()
        let line = "CUE HEARD epoch \(epoch) cutoff \(String(format: "%.2f", cutoff)) \(isFinal ? "final" : "volatile") pieces \(pieces.count)"
            + " timed \(timed) \(first)…\(last) dropped \(dropped) · \(said) · now …\(heard.suffix(60)) · voice \(voiced)\n"
        // Standard error isn't buffered: a print to standard output can be lost when the test process ends.
        FileHandle.standardError.write(Data(line.utf8))
    }
    #endif

    /// A result cut where its time ranges change, each stretch with when it was said.
    private nonisolated static func pieces(of text: AttributedString) -> [HeardTranscript.Piece] {
        text.runs.map { run in
            let range = text[run.range].audioTimeRange
            return HeardTranscript.Piece(text: String(text[run.range].characters), start: range?.start.seconds, end: range?.end.seconds)
        }
    }

    // MARK: - Assets

    /// Downloads the language's model, telling `preparation` how far along it is. False when the
    /// download failed (no internet, most often).
    private func download(_ request: AssetInstallationRequest, of language: CueLanguage?, preparation: @escaping (SpeechPreparation) -> Void) async -> Bool {
        preparation(.downloading(language, progress: nil))
        let watcher = Task {
            // The system's download reports its own progress; read it while it runs.
            while !Task.isCancelled {
                preparation(.downloading(language, progress: request.progress.fractionCompleted))
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { watcher.cancel() }
        do {
            try await request.downloadAndInstall()
            return true
        } catch {
            return false
        }
    }

    /// What the recognizer listens for: the script's vocabulary, then My words (`RecognitionHints`).
    static func hints(in script: String, myWords: [String]) -> [String] {
        RecognitionHints.merged(script: vocabulary(in: script), myWords: myWords)
    }

    /// Names, brands and numbers a general model may not expect, as recognition hints. Text
    /// written without spaces has no word boundaries to cut a name out by, so it gives none.
    private static func vocabulary(in script: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for word in CueParser.stripCues(script).split(whereSeparator: \.isWhitespace) {
            let trimmed = word.trimmingCharacters(in: .punctuationCharacters)
            guard trimmed.count >= 3, !WordSegmenter.containsUnspacedScript(trimmed),
                  trimmed.first?.isUppercase == true || trimmed.contains(where: \.isNumber),
                  seen.insert(trimmed.lowercased()).inserted else { continue }
            result.append(trimmed)
            if result.count == 100 { break }
        }
        return result
    }

    /// A counter the transcript's task reads off the main actor, with the second of audio the latest discard happened at.
    private nonisolated final class Epoch: Sendable {
        private let value = Mutex((count: 0, cutoff: 0.0))
        var current: (count: Int, cutoff: Double) { value.withLock { $0 } }
        func advance(cutoff: Double) { value.withLock { $0 = ($0.count + 1, cutoff) } }
    }

    /// When a voice was heard in the audio fed so far (`VoicedStretches`), written on the audio thread, read by the transcript's task.
    private nonisolated final class HeardVoice: Sendable {
        private let value = Mutex(VoicedStretches())
        var current: VoicedStretches { value.withLock { $0 } }
        func hear(level: Float, from start: Double, to end: Double) { value.withLock { $0.hear(level: level, from: start, to: end) } }
    }

    // MARK: - Audio

    /// Converts microphone buffers to the analyzer's format on the audio thread. A new converter
    /// takes over when the buffers change format (the camera's audio and Studio's meter differ), so
    /// one recognition runs across a switch between Selfie and Studio. The inputs carry no start
    /// time of their own: the analyzer places them one after the other, so a new converter never
    /// sends it back in time (stamped from a converter's own clock, which starts at zero again, the
    /// analyzer ends the recognition: "timestamp overlaps or precedes").
    private nonisolated final class AudioFeed: Sendable {
        private let lock = NSLock()
        // Only touched while holding `lock`. A `Mutex` can't hold them: converting ties each
        // caller's buffer to the converter, which region checking rejects.
        private nonisolated(unsafe) var converter: AVAudioConverter?
        private nonisolated(unsafe) var sourceFormat: AVAudioFormat?
        private let analyzerFormat: AVAudioFormat
        private let input: AsyncStream<AnalyzerInput>.Continuation
        /// Seconds of audio handed to the analyzer: where its clock is, since it places the inputs one after the other.
        private let fed = Mutex(0.0)
        private let voice: HeardVoice

        var fedSeconds: Double { fed.withLock { $0 } }

        init(analyzerFormat: AVAudioFormat, input: AsyncStream<AnalyzerInput>.Continuation, voice: HeardVoice) {
            self.analyzerFormat = analyzerFormat
            self.input = input
            self.voice = voice
        }

        func append(_ buffer: AVAudioPCMBuffer) {
            let converted = lock.withLock { convert(buffer) }
            if let converted {
                let seconds = Double(converted.frameLength) / max(1, analyzerFormat.sampleRate)
                let end = fed.withLock { fed in
                    fed += seconds
                    return fed
                }
                voice.hear(level: Self.level(of: converted), from: end - seconds, to: end)
                input.yield(AnalyzerInput(buffer: converted))
            }
        }

        /// The buffer's loudness: the RMS of its first channel, as a share of full scale.
        private static func level(of buffer: AVAudioPCMBuffer) -> Float {
            let count = Int(buffer.frameLength)
            guard count > 0 else { return 0 }
            var sum: Float = 0
            if let samples = buffer.floatChannelData?[0] {
                for index in 0..<count { sum += samples[index] * samples[index] }
            } else if let samples = buffer.int16ChannelData?[0] {
                for index in 0..<count {
                    let sample = Float(samples[index]) / Float(Int16.max)
                    sum += sample * sample
                }
            } else {
                return 0
            }
            return (sum / Float(count)).squareRoot()
        }

        /// Called with `lock` held. Nil when the buffer can't be converted (it is skipped).
        private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
            let format = buffer.format
            if converter == nil || sourceFormat != format {
                converter = AVAudioConverter(from: format, to: analyzerFormat)
                sourceFormat = format
            }
            guard let converter else { return nil }
            let ratio = analyzerFormat.sampleRate / max(1, format.sampleRate)
            let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
            guard let output = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: capacity) else { return nil }
            nonisolated(unsafe) let source = buffer
            nonisolated(unsafe) var supplied = false
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                if supplied {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return source
            }
            guard status != .error, error == nil, output.frameLength > 0 else { return nil }
            return output
        }
    }
}
