//
//  CaptionTranscriber.swift
//  Cue Studio
//

import AVFoundation
import Speech

/// Transcribes a take on the device, word by word with timings, so captions follow the voice and
/// Clean Up can find filler words and retakes. Same recognizers and languages as Voice Following
/// (`SpeechLocaleResolver`): nothing leaves the iPhone and nothing is paid per use.
///
/// A recognizer listens in one language, and creators mix them: an English opening and a Portuguese
/// rest, or English phrases in Portuguese. When the take's script uses another language for a
/// stretch of its own (`ScriptLanguageRuns`), the take is heard in that language too and each
/// stretch comes from the recognizer that lines up with it (`MixedLanguageMerge`). A language this
/// iPhone can't listen in is left out, and the take is heard in the main one alone.
nonisolated enum CaptionTranscriber {
    /// The words and the language they were heard in (the main one). Throws `SpeechUnavailableReason`
    /// when no speech model on this device can listen in the main language (never another language
    /// instead), and `CancellationError` when the task is cancelled. Runs off the main actor.
    /// - Parameter myWords: the creator's names and terms (`MyWordsList`), listened for after the script's words.
    @concurrent
    static func transcript(
        in audio: URL, language: SpeechLanguageRequest, script: String = "", myWords: [String] = [],
        resolver: SpeechLocaleResolver = SpeechLocaleResolver(),
        progress: (@Sendable (CaptionProgress) -> Void)? = nil
    ) async throws -> TakeTranscript {
        progress?(.preparing)
        let route: SpeechRoute
        switch await resolver.resolve(language, scriptText: SpeechLocaleResolver.writing(of: script, for: language)) {
        case .success(let resolved): route = resolved
        case .failure(let reason): throw reason
        }
        try Task.checkCancellation()
        let code = route.locale.language.languageCode?.identifier ?? "en"
        let reading = ScriptLanguageRuns.reading(of: script, language: route.language)
        var routes = [(code: code, route: route)]
        var unheard: [String] = []
        for other in ScriptLanguageRuns.foreignCodes(in: reading, besides: code) {
            guard let cue = CueLanguage.matching(languageCode: other),
                  case .success(let found) = await resolver.resolve(.language(cue), scriptText: script) else {
                // A language this iPhone can't listen in: its stretches stay out, and the creator is told.
                unheard.append(other)
                continue
            }
            routes.append((other, found))
        }
        var heard: [MixedLanguageMerge.Heard] = []
        for (index, entry) in routes.enumerated() {
            try Task.checkCancellation()
            do {
                let words = try await listen(
                    in: audio, route: entry.route, script: script, myWords: myWords, progress: share(progress, pass: index, of: routes.count)
                )
                heard.append(.init(code: entry.code, words: words))
            } catch {
                // The main language must be heard; another one this iPhone can't download or run only costs
                // its stretch, which is reported rather than lost without a word.
                if index == 0 || error is CancellationError { throw error }
                unheard.append(entry.code)
            }
        }
        var words = MixedLanguageMerge.merge(heard, primary: code, reading: reading)
        // No word starts in the silence before the voice, times that don't fit the recording (a recognizer that finishes early)
        // are never passed off as measured, and words that run into each other meet where the voice dips between them.
        if let fine = try? AudioLevelReader.levels(of: audio, interval: 0.01) {
            let spoken = TranscriptTimingCheck.spokenSpan(levels: AudioLevelReader.combined(fine, every: 5), interval: 0.05)
            words = TranscriptTimingCheck.reconciled(TranscriptTimingCheck.startingWithTheVoice(words, spoken: spoken), spoken: spoken)
            words = WordBoundaries.atQuietestPoints(words, levels: fine, interval: 0.01)
        }
        return TakeTranscript(words: words, languageCode: Self.transcriptCode(for: route, code: code), unheardLanguages: unheard)
    }

    /// The code a transcript is kept under: the language's ("pt"), except Chinese, which carries its
    /// writing system ("zh-Hant") because the code alone would read Traditional characters as Simplified
    /// when the captions are built, reused or translated, and a regional variant Cue has, heard in its own
    /// locale, which carries its region ("pt-PT", "en-GB", "es-MX", "fr-CA"), so a take heard in European
    /// Portuguese is never reused for Brazilian captions, nor one heard in Brazil for European ones. Any
    /// other region is the language ("en-AU" is "en"), and a transcript saved as "pt" reads as Cue's pt-BR.
    static func transcriptCode(for route: SpeechRoute, code: String) -> String {
        let heard = CueLanguage.matching(language: route.locale.language)
        if code == "zh" { return heard?.chineseScriptIdentifier ?? code }
        guard let heard, heard.isRegionalVariant else { return code }
        return heard.rawValue
    }

    /// The take heard in one language. `SpeechTranscriber` that can't run or download here, or that hears nothing, gives its place to
    /// the system's dictation in the same language (`SecondListen`).
    private static func listen(
        in audio: URL, route: SpeechRoute, script: String, myWords: [String], progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> [TimedWord] {
        // The script's names and long words, then My words, so the recognizer listens for them (it still writes what it hears).
        let terms = RecognitionHints.merged(script: ScriptVocabulary.terms(in: script, language: route.language), myWords: myWords)
        // The system holds only a few languages at a time: take a place for this one first.
        await SpeechLocaleReservation.reserve(route.locale)
        guard route.engine == .transcriber else {
            return try await dictate(audio, route: route, terms: terms, progress: progress)
        }
        return try await SecondListen.words(whenNothingIsHeard: true) {
            try await transcribe(audio, route: route, terms: terms, progress: progress)
        } second: {
            // Never a download for it: it's there for a take the recognizer couldn't hear, most often without a connection.
            guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: route.locale),
                  route.language?.accepts(locale) ?? true else { return [] }
            let dictation = SpeechRoute(engine: .dictation, locale: locale, language: route.language)
            return try await dictate(audio, route: dictation, terms: terms, mayDownload: false, progress: progress)
        }
    }

    private static func transcribe(
        _ audio: URL, route: SpeechRoute, terms: [String], progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> [TimedWord] {
        func recognizer() -> SpeechTranscriber {
            SpeechTranscriber(locale: route.locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        }
        let transcriber = recognizer()
        try await install(transcriber, language: route.language, progress: progress)
        progress?(.transcribing(0))
        let length = try Self.length(of: audio)
        // A recognizer that was refused can't be used again: each try has its own.
        func alone() async throws -> [TimedWord] {
            try await RecognizerLimit.waitingForRoom {
                let transcriber = recognizer()
                let heard = words(of: transcriber.results, language: route.language, length: length, progress: progress) { $0.text }
                return try await analyze(audio, with: [transcriber], terms: terms, collecting: [heard])[0]
            }
        }
        // Dictation times the same words closer to the voice (`DictationTiming`), in the same pass over the take.
        guard let dictation = await dictationForTiming(route) else { return try await alone() }
        return try await SecondListen.words(whenNothingIsHeard: false) {
            let heard = words(of: transcriber.results, language: route.language, length: length, progress: progress) { $0.text }
            let timed = words(of: dictation.results, language: route.language, length: length, progress: nil) { $0.text }
            let both = try await analyze(audio, with: [transcriber, dictation], terms: terms, collecting: [heard, timed])
            return DictationTiming.retimed(both[0], by: both[1])
        } second: {
            // The dictation only lends its times: one that can't run here, or has no room beside another part of Cue that listens,
            // never costs the captions.
            try await alone()
        }
    }

    private static func dictate(
        _ audio: URL, route: SpeechRoute, terms: [String], mayDownload: Bool = true, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> [TimedWord] {
        func recognizer() -> DictationTranscriber {
            DictationTranscriber(
                locale: route.locale, contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange]
            )
        }
        guard try await install(recognizer(), language: route.language, mayDownload: mayDownload, progress: progress) else { return [] }
        progress?(.transcribing(0))
        let length = try Self.length(of: audio)
        return try await RecognizerLimit.waitingForRoom {
            let dictation = recognizer()
            let heard = words(of: dictation.results, language: route.language, length: length, progress: progress) { $0.text }
            return try await analyze(audio, with: [dictation], terms: terms, collecting: [heard])[0]
        }
    }

    /// Dictation in `route`'s language to time the transcriber's words by, when its model is already on this iPhone (never
    /// a download for it: the take is captioned by the transcriber's times instead) and the language is written with spaces
    /// between words (in Japanese, Chinese and Thai the two cut words differently).
    private static func dictationForTiming(_ route: SpeechRoute) async -> DictationTranscriber? {
        guard route.language?.writesWithoutSpaces == false,
              let locale = await DictationTranscriber.supportedLocale(equivalentTo: route.locale) else { return nil }
        let dictation = DictationTranscriber(
            locale: locale, contentHints: [], transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange]
        )
        guard await AssetInventory.status(forModules: [dictation]) == .installed,
              await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [dictation]) != nil else { return nil }
        return dictation
    }

    /// Progress of one of several passes over the take, as a share of the whole.
    private static func share(
        _ progress: (@Sendable (CaptionProgress) -> Void)?, pass: Int, of count: Int
    ) -> (@Sendable (CaptionProgress) -> Void)? {
        guard let progress, count > 1 else { return progress }
        return { update in
            if case .transcribing(let done) = update {
                progress(.transcribing((Double(pass) + done) / Double(count)))
            } else {
                progress(update)
            }
        }
    }

    /// Puts `module`'s model on this iPhone when it doesn't have it yet, reporting the system's progress; whether it's there. A
    /// download that fails says the language has to be downloaded, which the creator can do something about.
    @discardableResult
    private static func install(
        _ module: any SpeechModule, language: CueLanguage?, mayDownload: Bool = true, progress: (@Sendable (CaptionProgress) -> Void)?
    ) async throws -> Bool {
        do {
            return try await SpeechModelInstaller.install(module, mayDownload: mayDownload, progress: progress)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            throw SpeechUnavailableReason.needsDownload(language)
        }
    }

    private static func length(of audio: URL) throws -> TimeInterval {
        let file = try AVAudioFile(forReading: audio)
        return Double(file.length) / max(1, file.processingFormat.sampleRate)
    }

    /// The words of `results` as they come, reporting how far into the take they reach.
    private static func words<Results: AsyncSequence & Sendable>(
        of results: Results, language: CueLanguage?, length: TimeInterval, progress: (@Sendable (CaptionProgress) -> Void)?,
        text: @escaping @Sendable (Results.Element) -> AttributedString
    ) -> Task<[TimedWord], any Error> where Results.Element: Sendable {
        Task {
            var words: [TimedWord] = []
            for try await result in results {
                let heard = text(result)
                var resultWords: [TimedWord] = []
                for run in heard.runs {
                    guard let range = heard[run.range].audioTimeRange else { continue }
                    let text = String(heard[run.range].characters)
                    resultWords += spread(text, start: range.start.seconds, end: range.end.seconds, language: language)
                    if length > 0 { progress?(.transcribing(min(1, range.end.seconds / length))) }
                }
                words += SettledLastWord.applied(to: resultWords)
            }
            return words
        }
    }

    /// One pass of `modules` over the take, and what each `collecting` task (one per module, in order) read of it.
    private static func analyze(
        _ audio: URL, with modules: [any SpeechModule], terms: [String], collecting: [Task<[TimedWord], any Error>]
    ) async throws -> [[TimedWord]] {
        let analyzer = SpeechAnalyzer(modules: modules)
        // Read through the app's own reader (`AudioFileAnalyzerInput`), not `analyzeSequence(from:)`: that one stops the whole take
        // with -39 when the sound ends a moment before the length its file states.
        let format = try await AudioFileAnalyzerInput.format(of: audio, for: modules)
        if !terms.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = terms
            // Only a hint: a model that ignores it still listens.
            try? await analyzer.setContext(context)
        }
        do {
            try await withTaskCancellationHandler {
                let last: CMTime?
                if let format {
                    try await analyzer.prepareToAnalyze(in: format)
                    last = try await analyzer.analyzeSequence(AudioFileAnalyzerInput(url: audio, format: format))
                } else {
                    // No format the modules take here (the simulator): the system's own reading says why.
                    last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: audio))
                }
                if let last {
                    try await analyzer.finalizeAndFinish(through: last)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
            } onCancel: {
                collecting.forEach { $0.cancel() }
                Task { await analyzer.cancelAndFinishNow() }
            }
            try Task.checkCancellation()
        } catch {
            collecting.forEach { $0.cancel() }
            throw error
        }
        var heard: [[TimedWord]] = []
        for collector in collecting {
            heard.append(try await collector.value)
        }
        return heard
    }

    /// A run can hold several words; keep its measured interval on all of them. There is no
    /// evidence for where any individual word starts, so never divide the duration arbitrarily.
    /// Languages written without spaces (Japanese, Chinese, Thai) are split into dictionary words,
    /// in the language heard (`WordTokenizer`, the same cut as Voice Following's).
    static func spread(_ text: String, start: TimeInterval, end: TimeInterval, language: CueLanguage? = nil) -> [TimedWord] {
        let pieces = CaptionText.words(in: text, language: language)
        guard !pieces.isEmpty, end > start else { return [] }
        let isEstimated = pieces.count > 1
        return pieces.map { word in
            TimedWord(text: word, start: start, end: end, isEstimated: isEstimated)
        }
    }
}
