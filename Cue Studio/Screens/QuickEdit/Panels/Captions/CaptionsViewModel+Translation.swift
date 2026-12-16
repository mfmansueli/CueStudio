//
//  CaptionsViewModel+Translation.swift
//  Cue Studio
//

import Foundation

/// Captions in other languages, translated on the iPhone (Apple's Translation framework, nothing
/// sent anywhere, nothing paid per use): sentence by sentence for context, kept apart from the
/// original, corrected by hand, and marked outdated when the original changes. Whether a pair can
/// be translated is asked each time; when it can't, the translation can still be written by hand.
extension CaptionsViewModel {
    /// The language the captions are in: what speech recognition heard, the language picked for
    /// them, or what their text reads as.
    var captionSourceLanguage: Locale.Language? {
        if let code = edit.captionTranscript?.languageCode {
            var heard = Locale.Language(identifier: code)
            // One heard in a regional variant ("pt-PT") is translated from its language, as every transcript was before the
            // variants: Apple's Translation translates between languages.
            if heard.region != nil, let language = heard.languageCode { heard = Locale.Language(languageCode: language) }
            // A transcript saved before Chinese kept its writing system says only "zh": the lines show which one.
            guard code == "zh" else { return heard }
            return LanguageDetector.dominantLanguage(in: edit.captions.map(\.text).joined(separator: " "))
                .flatMap { $0.languageCode?.identifier == "zh" ? $0 : nil } ?? edit.captionLanguage?.locale.language ?? heard
        }
        if let language = edit.captionLanguage { return language.locale.language }
        // Read from the lines, in the writing system they use (Traditional or Simplified Chinese).
        return LanguageDetector.dominantLanguage(in: edit.captions.map(\.text).joined(separator: " "))
    }

    /// Languages to translate into: every language Cue knows but the captions' own, never a regional variant (Apple's Translation
    /// translates between languages, not into en-GB or pt-PT).
    var translationTargets: [CueLanguage] {
        let source = captionSourceLanguage?.languageCode?.identifier
        return CueLanguage.bases.filter { $0.languageCode != source }
    }

    func translation(_ language: CueLanguage) -> CaptionTranslation? {
        edit.captionTranslations.first { $0.language == language }
    }

    /// Asks whether this iPhone can translate the captions into `target`, then hands the request to
    /// the view's translation task. `replacingRevised` translates corrected lines again too;
    /// `shows` shows the captions in `target` when done.
    func translateCaptions(to target: CueLanguage, replacingRevised: Bool = false, shows: Bool = false) async {
        guard isReady, !translationState.isWorking, !edit.captions.isEmpty else { return }
        guard let source = captionSourceLanguage else {
            translationState = .unknownSource
            return
        }
        translationState = .checking
        let check = UUID()
        translationCheck = check
        let support = await translations.support(from: source, to: target.locale.language)
        // Cancelled (or closed) while asking: the answer isn't used.
        guard translationCheck == check, translationState == .checking, !isClosed else { return }
        translationCheck = nil
        guard support != .unsupported else {
            translationState = .unsupported(source: Self.name(of: source), target: target)
            return
        }
        ask(TranslationRequest(
            source: source, target: target, replacingRevised: replacingRevised, needsDownload: support == .downloadable, shows: shows
        ))
    }

    /// Hands `request` to the view's translation task.
    private func ask(_ request: TranslationRequest) {
        translationState = request.needsDownload ? .downloading(request.target) : .translating
        lastTranslationRequest = request
        translationRequest = request
    }

    /// Download or Try again at the end of the status line: what was asked for last, once more.
    func retryTranslation() async {
        guard let last = lastTranslationRequest else { return }
        await translateCaptions(to: last.target, replacingRevised: last.replacingRevised, shows: last.shows)
    }

    /// The system's download sheet closed half way says the download goes on in the background: once the language is on the iPhone, what
    /// was asked for is translated, without another tap. Asked every few seconds while it is missing (`CaptionTranslationRunner`).
    func translateOnceDownloaded() async {
        guard case .needsDownload(let target) = translationState, let last = lastTranslationRequest, last.target == target else { return }
        let support = await translations.support(from: last.source, to: target.locale.language)
        guard support == .installed, translationState == .needsDownload(target), !isClosed, !edit.captions.isEmpty else { return }
        ask(TranslationRequest(source: last.source, target: target, replacingRevised: last.replacingRevised, shows: last.shows))
    }

    /// The view's translation task gave a session for `request`: translates every sentence and
    /// keeps the result as one undo step. A request that was replaced or stopped meanwhile is
    /// dropped.
    func performTranslation(_ request: TranslationRequest, with session: CaptionTranslationSession) async {
        guard translationRequest == request else { return }
        if request.needsDownload, await !downloads(request, with: session) { return }
        let captions = edit.captions
        let sentences = CaptionTranslationBuilder.sentences(from: captions)
        do {
            let translated = try await session.translate(sentences.map(CaptionTranslationBuilder.text(of:)))
            guard translationRequest == request, !isClosed else { return }
            let lines = zip(translated, sentences).flatMap { CaptionTranslationBuilder.lines($0, for: $1) }
            let merged = CaptionTranslationBuilder.merged(
                lines, keeping: translation(request.target), captions: captions, replacingRevised: request.replacingRevised
            )
            change { snapshot in
                var translations = snapshot.captionTranslations ?? []
                translations.removeAll { $0.language == request.target }
                translations.append(CaptionTranslation(language: request.target, lines: merged))
                snapshot.captionTranslations = translations
                if request.shows { snapshot.captionDisplay = .translation(request.target) }
            }
            translationRequest = nil
            translationState = .idle
            toast.show(String(localized: "Translated to \(request.target.localizedName)"), kind: .cue)
        } catch CaptionTranslationError.unsupportedPair {
            // The system found out the pair can't be translated after all: said as it is, not as "try again".
            guard translationRequest == request else { return }
            translationRequest = nil
            translationState = .unsupported(source: Self.name(of: request.source), target: request.target)
        } catch {
            // The system's download sheet closed comes here as a plain failure (measured on an iPhone 15 Pro, 16/12/2026): what is
            // missing is the language, so that is what is said.
            let support = await translations.support(from: request.source, to: request.target.locale.language)
            guard translationRequest == request else { return }
            translationRequest = nil
            if support == .downloadable {
                translationState = .needsDownload(request.target)
            } else if error is CancellationError {
                translationState = .idle
            } else {
                noteFailure(error, "translate")
                translationState = .failed
            }
        }
    }

    /// Waits for the language `request` needs; false when there is nothing to translate after it. A download closed or lost (no
    /// connection) is said with Download at hand: going quiet looked like nothing had happened.
    private func downloads(_ request: TranslationRequest, with session: CaptionTranslationSession) async -> Bool {
        do {
            try await session.prepare()
            guard translationRequest == request, !isClosed else { return false }
            translationState = .translating
            return true
        } catch {
            guard translationRequest == request else { return false }
            if !(error is CancellationError) { noteFailure(error, "translateDownload") }
            translationRequest = nil
            translationState = .needsDownload(request.target)
            return false
        }
    }

    /// A language's name in the interface's language, with its writing system where there are two
    /// ("Chinese (Traditional)").
    private static func name(of language: Locale.Language) -> String {
        if let cue = CueLanguage.matching(language: language), cue.isChinese { return cue.localizedName }
        return Locale.interface.localizedString(forLanguageCode: language.languageCode?.identifier ?? "") ?? language.maximalIdentifier
    }

    /// The Translate sheet, on the language the captions show in, or the first one there is. Which one is kept here and not in the
    /// sheet: the system's download sheet takes its place, and it came back on another language (measured on an iPhone 15 Pro).
    func openTranslations() {
        translationTarget = edit.captionDisplay.language ?? edit.captionTranslations.first?.language
        showsTranslation = true
    }

    /// Stops translating; what was there stays.
    func cancelTranslation() {
        translationCheck = nil
        translationRequest = nil
        translationState = .idle
    }

    /// A translation to write by hand (when this iPhone can't translate the pair, or by choice):
    /// one empty line over each original line.
    func writeTranslation(_ language: CueLanguage) {
        guard translation(language) == nil else { return }
        let lines = edit.captions.map { cue in
            TranslatedCaptionLine(
                cueIDs: [cue.id], sourceText: cue.text, text: "", start: cue.start, end: cue.end, sourceID: cue.sourceID, isRevised: true
            )
        }
        change { snapshot in
            var translations = snapshot.captionTranslations ?? []
            translations.append(CaptionTranslation(language: language, lines: lines))
            snapshot.captionTranslations = translations
        }
        translationState = .idle
    }

    /// A corrected (or written) translated line.
    func setTranslatedText(_ language: CueLanguage, line id: UUID, _ text: String) {
        change { snapshot in
            guard var translations = snapshot.captionTranslations,
                  let index = translations.firstIndex(where: { $0.language == language }),
                  let line = translations[index].lines.firstIndex(where: { $0.id == id }) else { return }
            translations[index].lines[line].text = text
            translations[index].lines[line].isRevised = true
            snapshot.captionTranslations = translations
        }
    }

    /// The translated line now reads as its original does now: no longer outdated.
    func markTranslationCurrent(_ language: CueLanguage, line id: UUID) {
        let byID = Dictionary(edit.captions.map { ($0.id, $0) }) { first, _ in first }
        change { snapshot in
            guard var translations = snapshot.captionTranslations,
                  let index = translations.firstIndex(where: { $0.language == language }),
                  let line = translations[index].lines.firstIndex(where: { $0.id == id }) else { return }
            let originals = translations[index].lines[line].cueIDs.compactMap { byID[$0] }
            translations[index].lines[line].sourceText = CaptionText.joined(originals.map(\.text))
            snapshot.captionTranslations = translations
        }
    }

    func deleteTranslation(_ language: CueLanguage) {
        change { snapshot in
            snapshot.captionTranslations?.removeAll { $0.language == language }
            if snapshot.captionDisplay?.language == language { snapshot.captionDisplay = .original }
        }
    }

    /// Which captions show (and export): one undo step.
    func setCaptionDisplay(_ display: CaptionDisplay) {
        change { $0.captionDisplay = display }
    }
}
