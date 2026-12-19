//
//  PrompterViewModel+Continuation.swift
//  Cue Studio
//

import Foundation

/// Where the text waits before a take (`TakeParts.next`: the next take goes on where the last one stopped), and where in the script each take
/// starts and stops (`TakeReading`): places in the text, never scroll offsets.
extension PrompterViewModel {
    // MARK: - Where the next take starts

    /// Back (‹) from a take's review, "Record again", the watch and the Remote: the camera, for the next take.
    func recordNextTake() async {
        // Next part on an older video's review (opened from Takes) records into that video, not the newest one.
        if TakeContinuation.isEnabled, let take = reviewingTake, take.scriptID == script?.id, let video = take.videoKey.video {
            startedVideo = video
        }
        await leaveReview {
            if TakeContinuation.backContinues { putTextWhereTheTakesStopped() } else { putTextAtTheTop() }
        }
    }

    /// Retake on a take's review: the camera, from where that take started.
    func retake() async {
        let take = reviewingTake
        await leaveReview {
            if TakeContinuation.isEnabled, let take, let script, take.scriptID == script.id, let words = currentWords(),
               let start = TakeParts.start(of: take, in: script) {
                putText(at: words.word(at: start), of: words)
                placedText = .retake
                textWasMoved = false
            } else {
                putTextAtTheTop()
            }
            isRetake = true
            retakenVideo = take?.videoKey.video
            redoneTake = nil
            refreshPartsInCamera()
        }
    }

    /// Before you edit's Record on a part still to record, from a review: the camera for the reviewed take's video, with the text at `part`
    /// ("Picking up the part still to record"), whichever part `TakeParts.next` would have given.
    func recordPart(at part: ScriptPlace) async {
        let video = reviewingTake?.videoKey.video
        await leaveReview {
            if let video, TakeContinuation.isEnabled {
                startedVideo = video
                askedPart = part
            }
            putTextWhereTheTakesStopped()
        }
    }

    /// The text where the next take starts (`TakeParts.next`, or the part asked for, `askedPart`): opening the recorder, coming back from a
    /// review, entering Selfie for the first time. Studio and the first flight's practice record nothing, so they start at the top.
    func putTextWhereTheTakesStopped() {
        rehearsal = nil
        refreshPartsInCamera()
        if mode == .selfie, !isPractice, let part = askedPart, let words = currentWords() {
            putText(at: words.word(at: part), of: words)
            placedText = .missingPart
            textWasMoved = false
            isRetake = false
            retakenVideo = nil
            return
        }
        guard mode == .selfie, !isPractice, let script, let row = recordingVideo, let newest = takes.takes(in: row).first,
              case let video = takes.parts(of: newest, script: script), let next = video.next, let words = currentWords() else {
            putTextAtTheTop()
            return
        }
        putText(at: words.word(at: next.start), of: words)
        placedText = video.nextFillsAGap ? .missingPart : .continues
        textWasMoved = false
        isRetake = false
        retakenVideo = nil
    }

    // MARK: - Parts in the camera

    /// The video's parts as the camera shows them (`PartsInCamera`), and what the newest take was of them: nil for a video of whole takes,
    /// one not started, or no script (the camera as it always was).
    func refreshPartsInCamera() {
        guard TakeContinuation.isEnabled, let script, let row = recordingVideo, let newest = takes.takes(in: row).first else {
            partsInCamera = nil
            return
        }
        let video = takes.parts(of: newest, script: script)
        var places = ScriptTakePlaces(script: script)
        let spans = video.parts.compactMap { part -> Range<Int>? in
            if let words = part.words { return words }
            guard let start = places.start(of: part.take), let end = places.end(of: part.take)?.next else { return nil }
            return start..<max(start, end)
        }
        var parts = PartsInCamera(spans: spans, wordCount: places.now.count, isWhole: video.isInParts && video.next == nil)
        guard parts.partCount > 1 || parts.segments.contains(where: { !$0.isRecorded }) else {
            partsInCamera = nil
            return
        }
        let tries = video.part(holding: newest).map { $0.tries.count + 1 } ?? 1
        parts.newest = .init(number: parts.part(startingAt: places.start(of: newest) ?? 0).number, isRedone: tries > 1)
        partsInCamera = parts
        matchTheFirstPart(of: video)
    }

    /// While a video has parts, the camera records in its first part's frame, resolution and frame rate, for this session (decision D,
    /// 17/12/2026): the parts join with no crop and no repeated frames. Its network's recommended setup isn't offered meanwhile.
    private func matchTheFirstPart(of video: TakeParts) {
        guard mode == .selfie, !isPractice, !recordsForEdit, !isRecording, let first = video.parts.first?.take else { return }
        var camera = session.camera
        camera.aspect = first.aspect
        camera.resolution = first.resolution
        camera.frameRate = first.frameRate
        if camera != session.camera { session.camera = camera }
    }

    /// "Create for" from the recorder's chip (the Scripts dock's picker): the network of this recording only. The next takes are filed
    /// under it, the safe zone follows it and its setup is offered; the script keeps its own network. Each network is a video of its own
    /// (`TakeVideoKey`): leaving one recorded in parts says so, with the way back (decision C, 17/12/2026).
    func setPlatform(_ platform: Platform) {
        sheet = nil
        let before = self.platform
        let leavesParts = platform != before && partsInCamera != nil && mode == .selfie && !isPractice
        chosenPlatform = platform
        refreshPartsInCamera()
        offerRecommendation()
        takesChanged()
        guard leavesParts else { return }
        let back = ToastAction(title: String(localized: "Back")) { [weak self] in self?.setPlatform(before) }
        toast.show(String(localized: "\(platform.label) is a video of its own"), action: back)
    }

    // MARK: - Rehearsing

    /// Play in Selfie without recording is a rehearsal: where it starts is kept, and Record goes back there (decision H, 17/12/2026), unless
    /// the creator moves the text by hand meanwhile.
    func noteRehearsalStart() {
        guard mode == .selfie, !isPractice, !isRecording, !isStartingTake, countdown == nil, rehearsal == nil,
              let place = placeBeingRead else { return }
        rehearsal = (place, placedText, textWasMoved)
    }

    /// Record after a rehearsal: the text back where the rehearsal started, waiting as it did there.
    func endRehearsal() {
        guard let rehearsal else { return }
        self.rehearsal = nil
        guard mode == .selfie, !isRecording, let words = currentWords() else { return }
        pause()
        putText(at: words.word(at: rehearsal.start), of: words)
        placedText = rehearsal.placed
        textWasMoved = rehearsal.wasMoved
    }

    /// What the line over the controls says of the parts: after a take that is a part, while the text waits where the next one starts, and
    /// once the video is whole, while the text waits at the top.
    var partsNote: CameraPartsNote? {
        guard mode == .selfie, !isRecording, !isPractice, !showsRecommendation, reviewingTake == nil, let parts = partsInCamera else { return nil }
        if parts.isWhole { return placedText == nil && !textWasMoved && engine.offset == 0 ? .allIn(parts.partCount) : nil }
        guard placedText == .continues, let newest = parts.newest else { return nil }
        return newest.isRedone ? .redone(newest.number) : .partIn(newest.number)
    }

    /// A take stopped inside the script is a part: the camera stays, the text waiting where the next one starts, with the line that says so
    /// (canvas, 17/12/2026); its review is a tap away on the last take. One that read to the end, a whole take or no script opens its review.
    /// Back from a take's review, the video left Cue (saved or shared), so Takes is where it now lives. A part of a video whose parts are
    /// apart never is (a part stays in Cue, decision A; one saved by an older version too): the camera stays for the parts still to come.
    var reviewedVideoIsDone: Bool {
        guard let take = takes.take(id: reviewingTake?.id), take.isExported else { return false }
        let parts = takes.parts(of: take, script: library.script(id: take.scriptID))
        return !parts.isInParts || TakeStage.holder(of: takes.siblings(of: take), playing: parts.parts.map(\.take.id)) != nil
    }

    /// A take that read none of the script (Voice with nobody speaking or with words the recognizer missed, a text that never moved) is
    /// no part: it opens its review like a take without a script, so minutes recorded never end on the camera with no word.
    var stopsAsAPart: Bool {
        TakeContinuation.isEnabled && hasScript && mode == .selfie && !isPractice && takeReading != nil && !takeReadsToTheEnd && !takeReadNothing
    }

    /// The take ends where it started: not a word of the script read.
    private var takeReadNothing: Bool {
        guard let reading = takeReading, let words = currentWords() else { return false }
        return words.word(at: reading.end) <= words.word(at: reading.start)
    }

    /// "Redo this part": the camera again from where the newest take started; the new try becomes that part, the first one stays in Takes.
    func redoThisPart() {
        guard let script, let row = recordingVideo, let newest = takes.takes(in: row).first, let words = currentWords() else { return }
        putText(at: words.word(at: TakeParts.start(of: newest, in: script) ?? .top), of: words)
        placedText = .retake
        textWasMoved = false
        isRetake = true
        retakenVideo = newest.videoKey.video
        redoneTake = newest.id
    }

    /// "Done · Edit video · N parts": the newest take's review, opening the editor on the video (where Before you edit puts the parts in order).
    func editTheVideo() {
        guard let row = recordingVideo, let newest = takes.takes(in: row).first else { return }
        reviewOpensEditor = true
        reviewingTake = newest
    }

    // MARK: - Keeping the text at its word

    /// Puts the word the text waits at back on the guide, each time the layout reports a part of itself (its first measures, another font or
    /// width, the box narrowing as a take starts). The last report has the final measures.
    ///
    /// It must settle (the screen froze on 17/12/2026 when it didn't): it moves the text only when the word is somewhere else by more than half
    /// a point, never while the text plays (except while the box narrows, `isHeldInPlace`), and at most `LayoutAnchor.seekBudget` times for one
    /// placing. Layouts that keep answering each other past that let go of the word: the text stays where it is.
    func reanchorToReadingWord() {
        guard let anchor = layoutAnchor, !isPlaying || isHeldInPlace, let offset = anchor.words.offset(
            forWord: anchor.word, paragraphFrames: paragraphFrames, lineHeight: lineHeight, endOffset: engine.endOffset
        ) else { return }
        if abs(min(engine.endOffset, max(0, offset)) - engine.offset) > LayoutAnchor.tolerance {
            guard anchor.seeks < LayoutAnchor.seekBudget else {
                layoutAnchor = nil
                return
            }
            layoutAnchor?.seeks += 1
            engine.seek(to: offset)
        }
        // A word already heard since (the box narrowing as a take starts) stays heard.
        guard followsSpeech, !(isPlaying && heardFirstWord) else { return }
        let word = scriptWords.word(at: anchor.place)
        guard speechTracker.position != word else { return }
        speechTracker.reset(to: word)
        speechLead.reset(to: word)
    }

    // MARK: - Another video

    /// ⤒ is a menu, Back to the top and New video, once the video being recorded has a take: before, the top is all there is.
    var offersNewVideo: Bool {
        guard TakeContinuation.isEnabled, mode == .selfie, !isPractice, let video = recordingVideo else { return false }
        return !takes.takes(in: video).isEmpty
    }

    /// New video: the same script, a video of its own (its own card in Takes, its own parts and star), from the top. Back to the top is
    /// another try of the opening of this one.
    func startNewVideo() {
        guard scriptID != nil else { return }
        bar.touch()
        pause()
        startedVideo = UUID()
        putTextAtTheTop()
        toast.show(String(localized: "New video"))
    }

    /// The text at its top, for a script with nothing to go on from.
    private func putTextAtTheTop() {
        putText(at: nil, of: nil)
        placedText = nil
        textWasMoved = false
        isRetake = false
        retakenVideo = nil
    }

    /// A take came or went (a deleted one's Undo) or another network was chosen while the text waits where Cue put it: the next take may start
    /// somewhere else. A text the creator moved stays where they left it.
    func takesChanged() {
        guard !textWasMoved, !isRetake, mode == .selfie, reviewingTake == nil, !recordsForEdit, !hasLeft,
              !isRecording, !isStartingTake, !isSavingTake, countdown == nil else { return }
        putTextWhereTheTakesStopped()
    }

    /// The text leaves the word it waited at: it scrolls, a finger moves it, or it goes back to the top.
    /// A move of the text by the creator's hand, while a take may be running.
    enum TextMove {
        /// Back to the top, a drag or a jump back: where the take got to is noted first (`noteCoverage`).
        case back
        /// A drag or a jump forward: the words it passes over aren't read, unless the text comes back to them (`noteJump`).
        case forward
    }

    func letTextMove(_ move: TextMove? = nil) {
        switch move {
        case .back: noteCoverage(moving: true)
        case .forward: noteJump()
        case nil: break
        }
        // A finger on the text decides where the next take starts, rehearsal or not.
        if move != nil, !isRecording { rehearsal = nil }
        if layoutAnchor != nil { layoutAnchor = nil }
        if placedText != nil { placedText = nil }
        hearsLastWords = false
        // Studio's text is its own: moving it never decides where a take starts.
        if mode == .selfie { textWasMoved = true }
    }

    /// What the line over the controls says (`ContinuationLine`), while the text waits where Cue put it. The recommended setup is answered first.
    var continuationNote: PlacedText? {
        guard mode == .selfie, !isRecording, !isPractice, !showsRecommendation, reviewingTake == nil else { return nil }
        return placedText
    }

    // MARK: - Each mode's place

    /// Where a mode was left, and why its text was there.
    struct PlaceLeft {
        let place: ScriptPlace
        let placedText: PlacedText?
    }

    /// Notes the place of the mode being left, while the layout is still its own.
    func keepPlace(of mode: PrompterMode) {
        guard let place = layoutAnchor?.place ?? wordOnTheGuide().flatMap({ currentWords()?.place(ofWord: $0) }) else { return }
        readingPlaces[mode] = PlaceLeft(place: place, placedText: placedText)
    }

    /// Each mode keeps its own place: coming back puts that word on the guide again, so what one does never moves the other. A mode not
    /// visited yet starts at the top, or in Selfie, which records, where the next take starts.
    func putBackPlace(of newMode: PrompterMode) {
        guard let words = currentWords() else { return }
        let left = readingPlaces[newMode]
        if left == nil, newMode == .selfie { return putTextWhereTheTakesStopped() }
        let word = left.map { words.word(at: $0.place) } ?? 0
        layoutAnchor = LayoutAnchor(words: words, word: word)
        placedText = left?.placedText
        resumeSpeech(at: word)
    }

    /// Reads on from `word` with a fresh transcript: the words heard before are still in the transcript's last words, and would match where
    /// they were read.
    func resumeSpeech(at word: Int) {
        guard followsSpeech else { return }
        speech.discardHeard()
        speechTracker.reset(to: word)
        speechLead.reset(to: word)
    }

    /// Recognition starts to follow: from the very word the text waits at, or else from what is on the guide.
    func followFromTheText() {
        guard let anchor = layoutAnchor else { return syncSpeechPosition() }
        let word = scriptWords.word(at: anchor.place)
        layoutAnchor = LayoutAnchor(words: scriptWords, word: word, holdsUntil: anchor.holdsUntil)
        resumeSpeech(at: word)
    }

    // MARK: - The recording box

    /// A take starts inside the script: its first word stays on the guide while the box narrows and its lines wrap again. At the top there is
    /// nothing to hold, and at the text's end `play` goes back to the top.
    func keepPlaceWhileTheBoxNarrows() {
        guard mode == .selfie, !goesBackToTheTop, let words = currentWords(), let place = placeBeingRead else { return }
        let word = words.word(at: place)
        guard word > 0 else { return }
        layoutAnchor = LayoutAnchor(words: words, word: word, holdsUntil: clock() + LayoutAnchor.boxNarrowing)
    }

    /// A take started inside the script a moment ago, and its box is still narrowing.
    var isHeldInPlace: Bool {
        guard let until = layoutAnchor?.holdsUntil else { return false }
        return clock() < until
    }

    /// Recording starts the text over: it was read to its end, and not put there to go on from.
    private var goesBackToTheTop: Bool {
        engine.isAtEnd && placedText == nil && session.camera.scrollsWithRecording
    }

    // MARK: - The script's words

    /// The script cut into words for one text and language, kept: it is asked when a take starts and stops and when a mode is entered.
    struct CountedWords {
        let text: String
        let language: CueLanguage?
        let words: ScriptWords
    }

    /// The words the script is counted in, the ones recognition follows while it does.
    func currentWords() -> ScriptWords? {
        guard let script else { return nil }
        if followsSpeech { return scriptWords.count > 0 ? scriptWords : nil }
        if let countedWords, countedWords.text == script.text, countedWords.language == script.language {
            return countedWords.words.count > 0 ? countedWords.words : nil
        }
        let words = ScriptWords(text: script.text, language: script.language)
        countedWords = CountedWords(text: script.text, language: script.language, words: words)
        return words.count > 0 ? words : nil
    }

    /// The word on the guide now, in this mode's layout.
    func wordOnTheGuide() -> Int? {
        guard !paragraphFrames.isEmpty, let words = currentWords() else { return nil }
        return words.wordIndex(
            atOffset: engine.offset, paragraphFrames: paragraphFrames, lineHeight: lineHeight, endOffset: engine.endOffset
        )
    }

    // MARK: - What a take reads

    /// The next word to read: the one after the last word heard while recognition follows (the text on screen runs a little ahead of it,
    /// `SpeechLead`), else the one the text was put at, else the one on the guide.
    private var placeBeingRead: ScriptPlace? {
        if followsSpeech { return scriptWords.place(ofWord: speechTracker.position) }
        if let layoutAnchor { return layoutAnchor.place }
        guard let words = currentWords(), let word = wordOnTheGuide() else { return nil }
        return words.place(ofWord: word)
    }

    /// The camera started recording: the take starts at the word on the line. At the text's end `play` goes back to the top first.
    func noteTakeStart() {
        takePart = partBeingRecorded
        askedPart = nil
        rehearsal = nil
        guard let words = currentWords() else {
            takeReading = nil
            videoSecondsBefore = 0
            recordingPart = nil
            return
        }
        let start = goesBackToTheTop ? .top : placeBeingRead ?? .top
        let word = words.word(at: start)
        takeReading = TakeReading(start: start, end: start, followedVoice: followsSpeech, isForEdit: recordsForEdit ? true : nil)
        recordingPart = partsInCamera?.part(startingAt: word)
        videoSecondsBefore = secondsOfTheVideo(before: word, of: words)
    }

    /// What the video's parts that play before `word` last: a take inside the script goes on a video that already has them.
    private func secondsOfTheVideo(before word: Int, of words: ScriptWords) -> TimeInterval {
        guard TakeContinuation.isEnabled, word > ScriptSentences.imprecision, let script, let video = takePart?.video,
              let newest = takes.takes.filter({ $0.scriptID == script.id && $0.part?.video == video }).max(by: { $0.recordedAt < $1.recordedAt })
        else { return 0 }
        let inParts = takes.parts(of: newest, script: script)
        let parts = zip(inParts.parts, inParts.seconds).map { part, seconds in
            (start: part.words?.lowerBound ?? words.word(at: TakeParts.start(of: part.take, in: script) ?? .top), seconds: seconds)
        }
        return VideoLengthGoal.secondsBefore(word, parts: parts)
    }

    /// The take being recorded has read the script to its end, as the video's parts count it (`ScriptSentences.reachesTheEnd`): the
    /// furthest it got, so going back to read a sentence again before Stop never makes it a part.
    var takeReadsToTheEnd: Bool {
        guard let script, let words = currentWords(), let word = furthestWord(of: words) else { return engine.isAtEnd }
        if word >= words.count { return true }
        let sentences = ScriptSentences(text: script.text, language: script.language)
        return sentences.reachesTheEnd(sentences.words.word(at: words.place(ofWord: word)), heard: followsSpeech)
    }

    /// One recording is one take, whatever it went back to read again: it covers from the earliest word the text was read at to the
    /// furthest it got (`TakeReading`). Noted on the recording's clock while the text plays, and before the text goes back.
    /// - Parameter moving: the creator is moving the text back: only how far it got counts, not where it is going.
    func noteCoverage(moving: Bool = false) {
        guard isRecording, let reading = takeReading, let words = currentWords(), let word = wordBeingRead(of: words) else { return }
        if !moving, isPlaying, let jump = reading.skipped?.last, jump.from == jump.to {
            // The text plays again after a jump forward: far past where the take had got to, the words between were skipped.
            if word > words.word(at: jump.from) + Self.wordsAJumpSkips {
                takeReading?.skipped?[(reading.skipped?.count ?? 1) - 1].to = words.place(ofWord: word)
            } else {
                takeReading?.skipped?.removeLast()
                if takeReading?.skipped?.isEmpty == true { takeReading?.skipped = nil }
            }
        } else if reading.skipped?.last.map({ $0.from == $0.to }) == true {
            return
        }
        if word > words.word(at: reading.end) { takeReading?.end = words.place(ofWord: word) }
        // A take that went back to the top (or a drag back) and read on from there covers that too, once the text plays from it.
        if !moving, isPlaying, word < words.word(at: reading.start) { takeReading?.start = words.place(ofWord: word) }
    }

    /// Past this many words, a drag forward skipped what it passed over (a few lines); closer, it only followed the reading.
    static let wordsAJumpSkips = 12

    /// The creator drags the text forward in a take: where the take had got to is kept, and the jump stays open until the text plays
    /// again (`noteCoverage`) or the take stops (nothing was read after it then).
    private func noteJump() {
        guard isRecording, takeReading != nil else { return }
        noteCoverage(moving: true)
        guard let reading = takeReading, reading.skipped?.last.map({ $0.from == $0.to }) != true else { return }
        takeReading?.skipped = (reading.skipped ?? []) + [TakeReading.Skip(from: reading.end, to: reading.end)]
    }

    /// The word being read now; the script's end once a text that only scrolls has read its last line.
    private func wordBeingRead(of words: ScriptWords) -> Int? {
        if !followsSpeech, hasReadTheLastLine(of: words) { return words.count }
        return placeBeingRead.map(words.word(at:))
    }

    /// The furthest the take got: where it is now, or further, where it was before the text went back.
    private func furthestWord(of words: ScriptWords) -> Int? {
        let now = wordBeingRead(of: words)
        guard let reading = takeReading else { return now }
        // Still where a jump forward left it, nothing read since: the take got no further than before the jump.
        if reading.skipped?.last.map({ $0.from == $0.to }) == true { return words.word(at: reading.end) }
        return max(now ?? 0, words.word(at: reading.end))
    }

    /// The video the take joins. With a script: the one being retaken or edited, else the one this session records (`recordingVideo`).
    /// Without, every take is a video of its own, part 1 (grouping them waits for 1.0.4).
    private var partBeingRecorded: TakePart {
        let video = retakenVideo ?? takes.take(id: editedTakeID)?.videoKey.video ?? recordingVideo?.video
        return video.map { TakePart(video: $0, redoes: isRetake ? redoneTake : nil) } ?? TakePart(video: UUID(), number: 1)
    }

    // MARK: - The recovery note

    /// Written before a frame is: a take Cue loses mid-way (closed, out of memory) comes back under this script and network, in this frame
    /// and quality (what the camera in use records of it), with this background, in its video and with what it read.
    func writeRecoveryNote(for file: URL) {
        let asked = session.camera
        let note = TakeRecoveryNote(
            scriptID: script?.id, scriptVersion: script?.version, platform: platform, aspect: asked.aspect,
            resolution: camera.recordableResolution(asked.resolution, frameRate: asked.frameRate) ?? asked.resolution,
            frameRate: asked.frameRate, background: camera.background.isActive ? camera.background : nil, reading: takeReading,
            part: takePart
        )
        note.write(for: file)
        recoveryNote = (note, file)
    }

    /// How often, in seconds of recording, the note says how far the take got.
    static let recoveryNoteSeconds = 5

    func noteRecordingSecond() {
        if recordingSeconds > 0, recordingSeconds.isMultiple(of: Self.recoveryNoteSeconds) { refreshRecoveryNote() }
    }

    /// The note says where the take got to (every few seconds, and when Cue leaves the screen, where the system may end it): a take lost
    /// mid-way comes back as the part it was, not one that stopped where it started.
    func refreshRecoveryNote() {
        noteCoverage()
        guard isRecording, let (saved, file) = recoveryNote, saved.reading != takeReading else { return }
        var note = saved
        note.reading = takeReading
        note.write(for: file)
        recoveryNote = (note, file)
    }

    /// The take stopped, however it did: where it got to. Asked before anything moves the text or lets go of recognition.
    func noteTakeEnd() {
        guard takeReading != nil, let words = currentWords(), let word = furthestWord(of: words) else { return }
        takeReading?.followedVoice = followsSpeech
        takeReading?.end = words.place(ofWord: word)
        recoveryNote = nil
        // A jump nothing was read after skipped nothing: the take ends before it.
        if takeReading?.skipped?.last.map({ $0.from == $0.to }) == true { takeReading?.skipped?.removeLast() }
        if takeReading?.skipped?.isEmpty == true { takeReading?.skipped = nil }
    }

    /// A text that only scrolls stops with its last line on the guide, which says nothing of its words: read, if the take scrolled there, or
    /// waited there for half the time they take (a take that starts on the last line never scrolls).
    private func hasReadTheLastLine(of words: ScriptWords) -> Bool {
        guard engine.isAtEnd else { return false }
        guard let layoutAnchor else { return true }
        let left = Double(words.count - min(words.count, layoutAnchor.word))
        return Double(recordingSeconds) * ReadTime.wordsPerMinute(speed: session.prompter.speed) / 60 >= left / 2
    }
}
