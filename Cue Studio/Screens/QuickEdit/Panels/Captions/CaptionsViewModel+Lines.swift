//
//  CaptionsViewModel+Lines.swift
//  Cue Studio
//

import Accessibility
import Foundation

/// Captions: made from what is said in the take (the script, when there is one, only lends its
/// spelling), then read and corrected line by line. Making them can be stopped; a failure or a stop
/// leaves the lines as they were, and lines the creator corrected are only replaced after asking.
/// Every change to the lines is an undo step.
extension CaptionsViewModel {
    // MARK: - Making captions

    /// The language captions listen in: the one picked for this take, else the script's (its own,
    /// or read from its text). Never Voice Following's or the interface's.
    var captionSpeechLanguage: SpeechLanguageRequest {
        edit.captionLanguage.map(SpeechLanguageRequest.language) ?? speechLanguageFor(session.captionScript)
    }

    /// Lines the creator corrected or wrote, which new captions would replace.
    var hasRevisedCaptions: Bool {
        edit.captions.contains { $0.isRevised || $0.origin == .manual }
    }

    /// Listens to the take (and a montage's other recordings) and makes the lines. Asks first when
    /// that would replace lines the creator corrected (`confirmsCaptionReplacement`), unless
    /// `replacingRevised`.
    func makeCaptions(replacingRevised: Bool = false, _ listen: CaptionListen = CaptionListen()) {
        guard isReady, !captionState.isWorking else { return }
        if hasRevisedCaptions, !replacingRevised {
            listenAfterAsking = listen
            confirmsCaptionReplacement = true
            return
        }
        listenAfterAsking = nil
        languagePickStep = nil
        if let picked = listen.picking {
            let before = snapshot
            pick(picked)
            if snapshot != before { languagePickStep = (before, snapshot) }
        }
        let recordings = captionRecordings(hearing: edit.captionLanguage)
        captionState = .working(.preparing)
        listeningSupportID = nil
        jobs.start(.captions) { [weak self, editing] request in
            guard let self else { return }
            // Progress arrives from the recognizer's own tasks; it only lands while this request is on.
            let report: @Sendable (CaptionProgress) -> Void = { [weak self] progress in
                Task { @MainActor in self?.receiveCaptionProgress(progress, for: request) }
            }
            var outcomes: [(source: UUID?, outcome: CaptionOutcome)] = []
            do {
                for recording in recordings {
                    try Task.checkCancellation()
                    let outcome: CaptionOutcome
                    if !listen.isAnew, let cached = transcript(of: recording.source), canReuse(cached, for: recording) {
                        // Lining the words up with the script (spelling, languages) is the same work
                        // `TakeEditService` does after listening: off the main actor, like there. My words' capitals too.
                        let words = cached.words
                        let script = recording.script
                        let language = CueLanguage.matching(languageCode: cached.languageCode)
                        let myWords = myWordsStore.words.words
                        let lines = await Task.detached {
                            CaptionBuilder.captions(heard: words, script: script, language: language, myWords: myWords)
                        }.value
                        try Task.checkCancellation()
                        outcome = .captions(lines, transcript: cached)
                    } else {
                        outcome = try await editing.captions(
                            forVideoAt: recording.url, script: recording.script, language: recording.language,
                            spokenAmong: recording.candidates, progress: report
                        )
                    }
                    outcomes.append((recording.source, outcome))
                }
            } catch is CancellationError {
                finishCaptions(request, with: .cancelled)
                return
            } catch {
                noteFailure(error, "captions")
                finishCaptions(request, with: .failed)
                return
            }
            finishCaptions(request, outcomes: outcomes)
        }
    }

    /// Clips put in after the video had captions (a part recorded later, `QuickEditViewModel+NewParts`): each new recording is heard
    /// on its own and only its lines join the others. The lines already there, corrected ones too, stay as they are. They join the
    /// step that put the clips in (`step`: `EditHistory.position` after it) while it's still the last one, so one Undo takes back the
    /// part and its lines; else they're a step of their own. A clip taken out meanwhile gets none.
    func captionNewClips(_ sourceIDs: [UUID], joiningStep step: Int) {
        let ids = Set(sourceIDs)
        guard isReady, !ids.isEmpty, !edit.captions.isEmpty, !captionState.isWorking else { return }
        let recordings = captionRecordings(hearing: edit.captionLanguage).filter { $0.source.map(ids.contains) == true }
        guard !recordings.isEmpty else { return }
        captionState = .working(.preparing)
        listeningSupportID = nil
        jobs.start(.captions) { [weak self, editing] request in
            guard let self else { return }
            let report: @Sendable (CaptionProgress) -> Void = { [weak self] progress in
                Task { @MainActor in self?.receiveCaptionProgress(progress, for: request) }
            }
            var outcomes: [(source: UUID?, outcome: CaptionOutcome)] = []
            for recording in recordings {
                guard !Task.isCancelled else { break }
                // One that can't be heard leaves the others' lines in.
                guard let outcome = try? await editing.captions(
                    forVideoAt: recording.url, script: recording.script, language: recording.language,
                    spokenAmong: recording.candidates, progress: report
                ) else { continue }
                outcomes.append((recording.source, outcome))
            }
            joinNewClips(CaptionsHeard(outcomes), request: request, step: step)
        }
    }

    private func joinNewClips(_ heard: CaptionsHeard, request: EditorJobs.Ticket, step: Int) {
        guard jobs.isCurrent(request) else { return }
        captionState = .idle
        let playing = Set(edit.timeline.segments.compactMap(\.sourceID))
        var lines = heard.lines.filter { $0.sourceID.map(playing.contains) == true }
        let transcripts = heard.others.filter { $0.sourceID.map(playing.contains) == true }
        guard !lines.isEmpty else { return }
        if let settings = edit.captionCollection, let format = settings.format {
            lines = Self.blocked(lines, format: format, settings: settings, aspect: edit.aspect)
        }
        let sources = Set(transcripts.compactMap(\.sourceID))
        updateFindings { edit in
            edit.sourceTranscripts.removeAll { $0.sourceID.map(sources.contains) == true }
            edit.sourceTranscripts += transcripts
        }
        let join: (inout TakeEdit) -> Void = { edit in
            edit.captions = (edit.captions + lines).sorted { $0.start < $1.start }
            // The new clips' lines go with what was heard in them, kept by undo with the lines (`CaptionsHeardIn`).
            var heardIn = edit.captionsHeardIn ?? CaptionsHeardIn(take: edit.captionTranscript, sources: edit.sourceTranscripts)
            for transcript in transcripts { if let id = transcript.sourceID { heardIn.sources[id.uuidString] = transcript.languageCode } }
            edit.captionsHeardIn = heardIn
        }
        if !session.document.amendLastStep(at: step, join) { changeEdit(join) }
    }

    /// "Replace" where the creator was asked about the lines they corrected: listening goes on as it was asked for.
    func replaceCorrectedCaptions() {
        makeCaptions(replacingRevised: true, listenAfterAsking ?? CaptionListen())
    }

    /// "Try again" under a take that couldn't be listened to, or wasn't in every language its script uses: those lines aren't reused.
    func retryCaptions() {
        if case .missingLanguages = captionState { return makeCaptions(CaptionListen(isAnew: true)) }
        makeCaptions()
    }

    /// The languages captions hear a few seconds of a recording in, to listen to it in the one spoken: on Automatic, a take without
    /// a script's likely ones. None where the language is known, and it's heard in it straight away: the creator picked it, or
    /// wrote the script that was read.
    private func spokenCandidates(for script: Script?, picked: CueLanguage?) -> [CueLanguage] {
        picked == nil ? likelySpokenLanguagesFor(script) : []
    }

    /// What captions listen to with `picked` as the language spoken (nil: Automatic): the take (with its script), then each other
    /// recording the montage plays (a library take with its own script, a video with none).
    private func captionRecordings(hearing picked: CueLanguage?) -> [CaptionRecording] {
        let take = CaptionRecording(
            source: nil, url: session.videoURL, script: scriptText,
            language: picked.map(SpeechLanguageRequest.language) ?? speechLanguageFor(session.captionScript),
            candidates: spokenCandidates(for: session.captionScript, picked: picked)
        )
        var result = [take]
        for source in edit.sources where edit.timeline.segments.contains(where: { $0.sourceID == source.id }) {
            let script = source.script(takes: takes, library: library)
            let language = picked.map(SpeechLanguageRequest.language) ?? speechLanguageFor(script)
            result.append(CaptionRecording(
                source: source.id, url: EditMediaFiles.url(for: source.fileName), script: script?.text ?? "", language: language,
                candidates: spokenCandidates(for: script, picked: picked)
            ))
        }
        return result + supportVoices(hearing: picked)
    }

    /// The videos laid over the take whose own voice is captioned (`MediaOverlay.captionsItsVoice`), each heard on its own.
    private func supportVoices(hearing picked: CueLanguage?) -> [CaptionRecording] {
        edit.media.filter { $0.captionsItsVoice == true && $0.kind == .video && $0.hasSound == true }.map { media in
            CaptionRecording(
                source: media.id, url: EditMediaFiles.url(for: media.fileName), script: "",
                language: picked.map(SpeechLanguageRequest.language) ?? speechLanguageFor(nil),
                candidates: spokenCandidates(for: nil, picked: picked)
            )
        }
    }

    /// The voice of the video `id` laid over the take captioned in place of the main video's while it shows, or not. On, it's
    /// heard on its own now (when there are captions to join; else when they're made) and its lines join the others; off, its
    /// lines go (Undo brings them back). The main video's lines under it stay, and show again when it's off.
    func setCaptionsItsVoice(_ id: UUID, _ isOn: Bool) {
        guard isReady, let media = edit.media.first(where: { $0.id == id }), media.kind == .video, media.hasSound == true else { return }
        guard isOn else {
            // Still being listened to: it stops, so its lines can't come in after all.
            if listeningSupportID == id { cancelCaptions() }
            changeEdit { edit in
                guard let index = edit.media.firstIndex(where: { $0.id == id }) else { return }
                edit.media[index].captionsItsVoice = nil
                edit.captions.removeAll { $0.sourceID == id }
            }
            return
        }
        changeEdit { edit in
            guard let index = edit.media.firstIndex(where: { $0.id == id }) else { return }
            edit.media[index].captionsItsVoice = true
        }
        guard !edit.captions.isEmpty, !captionState.isWorking,
              let recording = supportVoices(hearing: edit.captionLanguage).first(where: { $0.source == id }) else {
            toast.show(String(localized: "Its voice is captioned when you make captions"))
            return
        }
        captionState = .working(.preparing)
        // What is listened to: this video's file. Removed, replaced or turned off meanwhile, its lines don't come in.
        let fileName = media.fileName
        listeningSupportID = id
        jobs.start(.captions) { [weak self, editing] request in
            guard let self else { return }
            let report: @Sendable (CaptionProgress) -> Void = { [weak self] progress in
                Task { @MainActor in self?.receiveCaptionProgress(progress, for: request) }
            }
            do {
                let outcome = try await editing.captions(
                    forVideoAt: recording.url, script: "", language: recording.language, spokenAmong: recording.candidates, progress: report
                )
                joinSupportVoice(id, fileName: fileName, outcome: outcome, request: request)
            } catch is CancellationError {
                finishCaptions(request, with: .cancelled)
            } catch {
                noteFailure(error, "captions")
                finishCaptions(request, with: .failed)
            }
        }
    }

    /// The support's lines in place of the ones it had, cut the way the others are; nothing heard is said. Only while the support
    /// is still there, still captions its voice and still plays the file that was heard.
    private func joinSupportVoice(_ id: UUID, fileName: String, outcome: CaptionOutcome, request: EditorJobs.Ticket) {
        guard jobs.isCurrent(request) else { return }
        listeningSupportID = nil
        guard let media = edit.media.first(where: { $0.id == id }), media.captionsItsVoice == true, media.fileName == fileName else {
            captionState = .idle
            return
        }
        guard case .captions(let found, var transcript) = outcome, !found.isEmpty else {
            captionState = .idle
            toast.show(String(localized: "No speech in this video"), kind: .problem)
            return
        }
        transcript.sourceID = id
        updateFindings { edit in
            edit.sourceTranscripts.removeAll { $0.sourceID == id }
            edit.sourceTranscripts.append(transcript)
        }
        var lines = found.map { line in
            var tagged = line
            tagged.sourceID = id
            return tagged
        }
        if let settings = edit.captionCollection, let format = settings.format {
            lines = Self.blocked(lines, format: format, settings: settings, aspect: edit.aspect)
        }
        let count = lines.count
        changeEdit { edit in
            edit.captions.removeAll { $0.sourceID == id }
            edit.captions = (edit.captions + lines).sorted { $0.start < $1.start }
        }
        captionState = .idle
        toast.show(String(localized: "\(count) lines from the support’s voice to check"), kind: .cue)
    }

    /// A transcript already made will do: in the language asked for, or (a take without a script on Auto) in the one it was found to
    /// be spoken in. One from before that could be any of Cue's languages is heard again.
    private func canReuse(_ transcript: CaptionTranscript, for recording: CaptionRecording) -> Bool {
        guard recording.candidates.isEmpty else { return transcript.isCurrent }
        guard transcript.hearsEveryScriptLanguage else { return false }
        let heard = CueLanguage.matching(languageCode: transcript.languageCode)
        switch recording.language {
        case .language(let chosen): return heard == chosen
        case .detect:
            guard let heard, let written = SpeechLocaleResolver.target(for: recording.language)?.language else { return true }
            return heard.base == written.base
        }
    }

    /// Stops listening. The lines stay as they were.
    func cancelCaptions() {
        guard captionState.isWorking else { return }
        jobs.cancel(.captions)
        listeningSupportID = nil
        keepsCaptionsHiddenAfterListening = false
        captionState = .cancelled
    }

    /// Picks the language spoken in the take (nil: Automatic), as an undo step. Listening in another language stops, so its result
    /// can't land on this choice. Lines heard in another language are made again in this one, and so are the captions that only
    /// waited to know it; lines the creator corrected are asked about first, and keep their language when they stay.
    func setCaptionLanguage(_ language: CueLanguage?) {
        let wasAsked = captionState == .unavailable(.unknownLanguage)
        guard language != edit.captionLanguage || wasAsked else { return }
        if captionState.isWorking { cancelCaptions() }
        if let language { rememberSpokenLanguage(language) }
        let linesAreInAnother = !edit.captions.isEmpty && captionRecordings(hearing: language).contains { recording in
            transcript(of: recording.source).map { !canReuse($0, for: recording) } ?? false
        }
        // Back to Automatic from a language picked: without a script, what is spoken has to be found again.
        let findsAgain = language == nil && !edit.captions.isEmpty && session.captionScript == nil && edit.captionTranscript != nil
        guard linesAreInAnother || findsAgain || wasAsked else { return pick(language) }
        captionState = .idle
        makeCaptions(CaptionListen(picking: .some(language), isAnew: findsAgain))
    }

    private func pick(_ language: CueLanguage?) {
        if language != edit.captionLanguage { changeEdit { $0.captionLanguage = language } }
        captionState = .idle
    }

    /// How lines come and go (one undo step). Animations draw with a type preset: captions still in
    /// the old caption style take Cue's.
    func setCaptionAnimation(_ animation: CaptionAnimation) {
        change { snapshot in
            snapshot.captionAnimation = animation
            if snapshot.captionLook == nil, animation != .line {
                snapshot.captionLook = TypePreset.cue.look(for: .caption)
                snapshot.captionPreset = .cue
            }
        }
    }

    /// Lines whose words don't have their own times (written or corrected by hand): the effects go by
    /// their words shared across the line's time.
    var linesWithoutWordTiming: Int {
        edit.captions.filter { !$0.hasWordTiming }.count
    }

    func updateCaptionSettings(_ update: (inout CaptionSettings) -> Void) {
        let aspect = edit.aspect
        change { snapshot in
            guard var settings = snapshot.captionCollection else { return }
            let before = settings
            update(&settings)
            snapshot.captionCollection = settings
            Self.refit(&snapshot, from: before, aspect: aspect)
        }
    }

    /// Reset: the style the captions are in, whole (its look, motion, size and place), one undo step; how they are cut and the
    /// words marked for emphasis stay. The toast says what came back, with Undo, so Reset's reach is never a guess (owner,
    /// canvas 2 F2).
    func resetCaptionTheme() {
        guard let current = edit.captionCollection else { return }
        let aspect = edit.aspect
        let was = (edit.captionCollection, edit.captionPosition, edit.captionAnimation)
        change { snapshot in
            let before = snapshot.captionCollection
            let next = current.restyled(current.theme, full: true)
            snapshot.captionCollection = next
            snapshot.captionAnimation = next.motion?.nearestAnimation ?? .line
            snapshot.captionPosition = .bottom
            Self.refit(&snapshot, from: before, aspect: aspect)
        }
        guard (edit.captionCollection, edit.captionPosition, edit.captionAnimation) != was else { return }
        toast.show(String(localized: "Back to the whole \(current.theme.label) style: look, size and position"), action: undoAction)
    }

    /// The margins of the video's safe zone guide (`TakeEdit.safeGuide`) on its shape.
    var captionSafeMargins: SafeZoneMargins {
        CaptionSafeArea.margins(for: session.take, aspect: edit.aspect, pick: edit.safeGuide)
    }

    static func captionSafeMargins(for take: Take, aspect: AspectRatio) -> SafeZoneMargins {
        CaptionSafeArea.margins(for: take, aspect: aspect)
    }

    private func receiveCaptionProgress(_ progress: CaptionProgress, for request: EditorJobs.Ticket) {
        guard jobs.isCurrent(request), captionState.isWorking else { return }
        captionState = .working(progress)
    }

    private func finishCaptions(_ request: EditorJobs.Ticket, with state: CaptionState) {
        // A newer request, a stop or a closed editor: this result is no longer wanted.
        guard jobs.isCurrent(request) else { return }
        keepsCaptionsHiddenAfterListening = false
        captionState = state
        sayWhyThereAreNoCaptions()
    }

    /// Why there are no captions shows in the panel's status row with nothing else said: VoiceOver hears it.
    private func sayWhyThereAreNoCaptions() {
        switch captionState {
        case .noAudio, .noSpeech, .unavailable, .failed:
            if let message = captionState.message { AccessibilityNotification.Announcement(message).post() }
        default:
            break
        }
    }

    /// Lines from every recording that gave some; when none did, the take's own reason.
    private func finishCaptions(_ request: EditorJobs.Ticket, outcomes: [(source: UUID?, outcome: CaptionOutcome)]) {
        guard jobs.isCurrent(request) else { return }
        let shows = !keepsCaptionsHiddenAfterListening
        keepsCaptionsHiddenAfterListening = false
        let heard = CaptionsHeard(outcomes)
        var lines = heard.lines
        guard !lines.isEmpty else {
            switch outcomes.first?.outcome {
            case .noAudio?: captionState = .noAudio
            case .unavailable(let reason)?: captionState = .unavailable(reason)
            default: captionState = .noSpeech
            }
            sayWhyThereAreNoCaptions()
            return
        }
        // What was heard before in another language is set aside: undoing these lines brings it back with the old ones.
        updateFindings { $0.hear(take: heard.takeTranscript, others: heard.others) }
        // One undo step: the lines, shown (unless hidden while they were made).
        var made = snapshot
        made.captionsHeardIn = CaptionsHeardIn(take: heard.takeTranscript, sources: heard.others)
        startsCaptionsInDefaultStyle(&made)
        // New lines are cut by the edit's format (the default style's, else short phrases); an edit from before formats that already had
        // lines keeps making them its way until a format is picked.
        if var settings = made.captionCollection, settings.format != nil || edit.captions.isEmpty {
            let format = settings.format ?? .phrase
            settings.format = format
            made.captionCollection = settings
            lines = Self.blocked(lines, format: format, settings: settings, aspect: edit.aspect)
        }
        // A language picked for these lines and the lines are one step: Undo takes both back (the language never stays on the old lines).
        changeEdit(finishing: languagePickStep) { edit in
            edit.apply(made)
            edit.captions = lines
            edit.showsCaptions = shows
        }
        languagePickStep = nil
        // Lines made, but a language they should have had was left out, or a whole clip: the creator is told, never left to find out.
        let leavesAClipOut = outcomes.contains { $0.outcome == .unavailable(.unknownLanguage) }
        captionState = heard.unheardLanguages.isEmpty ? (leavesAClipOut ? .clipsLeftOut : .idle) : .missingLanguages(heard.unheardLanguages)
        // Auto captions turns into the list of the new lines.
        if panel == .autoCaptions { panel = .captions }
        toast.show(String(localized: "\(lines.count) lines to check"), kind: .cue)
    }

    // MARK: - Reading

    /// The lines timed to the edit (`CaptionMap`), worked out once per change of the lines or the cuts: a take of an hour has
    /// hundreds, read every frame and every move of a finger.
    var captionMap: CaptionMap {
        // Read here, so a view showing lines draws again when the edit changes.
        let edit = edit
        if let map = captionMapStore { return map }
        let map = CaptionMap(edit)
        captionMapStore = map
        return map
    }

    /// The lines in the order they play, with where (edited seconds); lines said in cut pieces are
    /// left out.
    var editedCaptionLines: [CaptionCue] {
        captionMap.lines
    }

    /// The line a caption shown in the edit comes from (a copy of a section shows it again under
    /// another identity).
    func captionCueID(forLine id: UUID) -> UUID {
        captionMap.cueID(forLine: id)
    }

    /// Where the line plays in the edit (edited seconds); nil when it was cut.
    func editedSpan(ofCaption id: UUID) -> TimeSpan? {
        captionMap.line(id)?.span
    }

    // MARK: - Correcting

    /// New words for a line: the times the voice gave are kept where the words still match.
    func setCaptionText(_ id: UUID, _ text: String) {
        let before = edit.captions
        updateCaption(id, key: "captionText.\(id)") { CaptionRevision.retimed($0, text: text) }
        // Typed words with no voice under them: said once, when the line starts asking for a look.
        if let note = Self.timingCheckNote(newTimingChecks(since: before)) { toast.show(note) }
    }

    /// Moves a line's start or end by `seconds` of the edit, never past its neighbors, the other
    /// end or the clip it shows in (a line's times are of its own recording). Its word times stay: a
    /// line moved by hand keeps its words where the voice put them.
    func nudgeCaption(_ id: UUID, edge: TrimHandle, by seconds: TimeInterval) {
        guard let span = editedSpan(ofCaption: id) else { return }
        let timeline = edit.timeline
        let lines = editedCaptionLines
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        // The clip the line shows in: its edge moves inside it, at its speed.
        let piece = timeline.segmentIndex(atEdited: edge == .start ? span.start : max(span.start, span.end - 0.000_1))
        let pieceStart = timeline.editedStart(ofSegmentAt: piece)
        let segment = timeline.segments[piece]
        let floor = max(index > 0 ? lines[index - 1].end : 0, edge == .start ? pieceStart : 0)
        let ceiling = min(index + 1 < lines.count ? lines[index + 1].start : edit.editedDuration, pieceStart + segment.duration)
        func source(_ edited: TimeInterval) -> TimeInterval {
            min(max(segment.sourceStart, segment.sourceStart + segment.sourceOffset(forEdited: edited - pieceStart)), segment.sourceEnd)
        }
        updateCaption(id, key: "captionNudge.\(id).\(edge)") { cue in
            var revised = cue
            guard segment.sourceID == cue.sourceID else { return cue }
            switch edge {
            case .start:
                revised.start = source(min(max(floor, span.start + seconds), span.end - CaptionCue.minimumDuration))
            case .end:
                revised.end = source(max(min(ceiling, span.end + seconds), span.start + CaptionCue.minimumDuration))
            }
            // Already at its limit: nothing changes, so no undo step.
            guard abs(revised.start - cue.start) > 0.000_1 || abs(revised.end - cue.end) > 0.000_1 else { return cue }
            revised.isRevised = true
            // Words now outside the line's time fold into it; the line keeps its look and its words.
            return CaptionRevision.fitted(revised)
        }
    }

    /// Moves or stretches a line on the timeline (`span` in seconds of the recording). A moved
    /// line takes its words along, so the word that lights up stays where it was in the line; a
    /// stretched one folds its words into the new time.
    func moveCaption(_ id: UUID, to span: TimeSpan) {
        updateCaption(id) { cue in
            var moved = cue
            let shift = span.start - cue.start
            let keepsLength = abs(span.duration - (cue.end - cue.start)) < 0.001
            moved.start = span.start
            moved.end = span.end
            if keepsLength, abs(shift) > 0.001 {
                moved.words = cue.words.map { word in
                    CaptionWord(text: word.text, start: word.start + shift, end: word.end + shift, isEstimated: word.isEstimated)
                }
            }
            moved.isRevised = true
            return CaptionRevision.fitted(moved)
        }
    }

    /// A line dragged along the timeline let go (`original`: where it played before, edited seconds). Its words carry the
    /// voice's times with it, so once it plays a tenth or more away from them it asks for a timing check ("Check timing" on its
    /// card, in the drag's own undo step), and the toast says where to fix it. A line whose times were only estimated never
    /// followed the voice: it says nothing.
    func noteMovedOffTheVoice(line lineID: UUID, from original: TimeSpan) {
        let cueID = captionCueID(forLine: lineID)
        guard let now = editedSpan(ofCaption: lineID), abs(now.start - original.start) >= 0.1,
              let cue = edit.captions.first(where: { $0.id == cueID }), !cue.needsTimingReview,
              cue.words.contains(where: { !$0.isEstimated }) else { return }
        updateCaption(cueID) { cue in
            var moved = cue
            moved.needsTimingReview = true
            return moved
        }
        sayUndoable(String(localized: "Line moved · Check timing in Captions"))
    }

    /// Splits a line before its word at `index`. Both parts were cut by hand: a caption format leaves them as they are.
    func splitCaption(_ id: UUID, beforeWord index: Int) {
        let before = edit.captions
        defer {
            // A line without word times splits by length: both halves are a guess.
            if let note = Self.timingCheckNote(newTimingChecks(since: before)) { sayUndoable(note) }
        }
        change { snapshot in
            guard var lines = snapshot.captions, let position = lines.firstIndex(where: { $0.id == id }),
                  var (first, second) = CaptionRevision.split(lines[position], beforeWord: index) else { return }
            first.keepsBlock = true
            second.keepsBlock = true
            lines[position] = first
            lines.insert(second, at: position + 1)
            snapshot.captions = lines
        }
    }

    /// Joins a line with the one that plays after it, when that's the next thing said in the same recording
    /// (`CaptionJoin`). The joined line was made by hand: a caption format leaves it as it is.
    func mergeCaptionWithNext(_ id: UUID) {
        guard case .next(let nextID) = CaptionJoin.next(after: id, in: edit) else { return }
        change { snapshot in
            guard var lines = snapshot.captions, let position = lines.firstIndex(where: { $0.id == id }),
                  let other = lines.firstIndex(where: { $0.id == nextID }) else { return }
            lines[position] = CaptionRevision.merged(lines[position], lines[other])
            lines[position].keepsBlock = true
            lines.remove(at: other)
            snapshot.captions = lines
        }
    }

    func deleteCaption(_ id: UUID) {
        change { snapshot in snapshot.captions?.removeAll { $0.id == id } }
    }

    /// Caption › Split: splits the line at the playhead, between the words nearest to it, and picks
    /// the second part.
    func splitCaptionAtPlayhead(_ id: UUID) {
        guard let cue = edit.captions.first(where: { $0.id == id }) else { return }
        let time = player.currentTime
        // The part of the line under the playhead (a copied clip shows it again).
        let instances = captionMap.instances.filter { $0.cueID == id }
        guard let span = (instances.first { $0.line.span.contains(time) } ?? instances.first)?.line.span else { return }
        guard time > span.start + 0.15, time < span.end - 0.15 else {
            toast.show(String(localized: "Move playhead into the line"), kind: .problem)
            return
        }
        let words = CaptionRevision.words(of: cue)
        guard words.count > 1 else {
            toast.show(String(localized: "Only one word here"), kind: .problem)
            return
        }
        let source = edit.timeline.sourceTime(forEdited: time)
        let index = CaptionRevision.splitIndex(of: cue, atSource: source)
        let before = Set(edit.captions.map(\.id))
        splitCaption(id, beforeWord: index)
        if let second = edit.captions.first(where: { !before.contains($0.id) }) { selection = .caption(second.id) }
        // The preview and the list show it: no toast (the player bar's Undo takes it back).
        announce(String(localized: "Line split"))
    }

    /// Caption line › Word timing: where word `index` ends and the next one starts (seconds of the recording), never closer than
    /// a tenth to their other ends. The two words now have times the creator set (no longer estimated), the line is revised and
    /// stops asking for a timing check once none of its words is estimated; one undo step a drag.
    func setWordBoundary(_ id: UUID, after index: Int, at time: TimeInterval) {
        updateCaption(id, key: "wordTiming.\(id).\(index)") { cue in
            var words = cue.lineWords
            guard words.indices.contains(index + 1) else { return cue }
            let low = words[index].start + 0.1
            let high = words[index + 1].end - 0.1
            guard low < high else { return cue }
            let boundary = min(max(time, low), high)
            words[index] = CaptionWord(text: words[index].text, start: words[index].start, end: boundary)
            words[index + 1] = CaptionWord(text: words[index + 1].text, start: boundary, end: words[index + 1].end)
            var timed = cue
            timed.words = words
            timed.isRevised = true
            if !words.contains(where: \.isEstimated) { timed.needsTimingReview = false }
            return timed
        }
    }

    /// Caption › Line break: the line goes on a new line before the word at `offset` (a character of its text, where the cursor
    /// is; nil: the word at the playhead), in the same caption. Return still goes on to the next caption. A line broken by hand
    /// keeps its edges whatever the format; deleting the break in the text takes it out.
    func breakCaptionLine(_ id: UUID, atCharacter offset: Int?) {
        guard let cue = edit.captions.first(where: { $0.id == id }) else { return }
        let words = CaptionText.words(in: cue.text)
        guard words.count > 1 else {
            toast.show(String(localized: "Only one word here"), kind: .problem)
            return
        }
        let before: Int
        if let offset {
            let typed = String(cue.text.prefix(max(0, offset)))
            let count = CaptionText.words(in: typed).count
            before = (typed.last?.isWhitespace ?? true) ? count : count - 1
        } else {
            before = CaptionRevision.splitIndex(of: cue, atSource: edit.timeline.sourceTime(forEdited: player.currentTime))
        }
        let index = min(max(1, before), words.count - 1)
        var breaks = cue.lineBreaks
        breaks.insert(index - 1)
        let text = CaptionText.joined(words, breaks: breaks)
        updateCaption(id) { cue in
            var broken = CaptionRevision.retimed(cue, text: text)
            broken.keepsBlock = true
            return broken
        }
        announce(String(localized: "Line break added"))
    }

    /// Caption › Join next.
    func joinCaption(_ id: UUID) {
        if let refusal = CaptionJoin.next(after: id, in: edit).refusal {
            toast.show(refusal, kind: .problem)
            return
        }
        mergeCaptionWithNext(id)
        announce(String(localized: "Joined with next line"))
    }

    /// Caption › Delete.
    func deleteCaptionLine(_ id: UUID) {
        selection = nil
        deleteCaption(id)
        Haptics.delete()
        sayUndoable(String(localized: "Line deleted"))
    }

    /// What was heard in a recording (nil: the take itself).
    private func transcript(of source: UUID?) -> CaptionTranscript? {
        guard let source else { return edit.captionTranscript }
        return edit.sourceTranscripts.first { $0.sourceID == source }
    }

    private func updateCaption(_ id: UUID, key: String? = nil, _ update: (CaptionCue) -> CaptionCue) {
        change(key: key) { snapshot in
            guard var lines = snapshot.captions, let position = lines.firstIndex(where: { $0.id == id }) else { return }
            lines[position] = update(lines[position])
            snapshot.captions = lines
        }
    }
}
