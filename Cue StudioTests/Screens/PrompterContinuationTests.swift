//
//  PrompterContinuationTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The recorder between two takes of one script: where its text waits, what the line over the controls says, and what still goes to the top.
@MainActor
@Suite("Prompter continuation")
struct PrompterContinuationTests {
    private let script: Script
    /// The first two parts of the script, newest first.
    private let twoParts: [Take]

    init() {
        let script = ContinuationData.script()
        self.script = script
        twoParts = [
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
    }

    private func recorder(_ script: Script? = nil, takes: [Take] = [], scrollMode: ScrollMode = .voice) -> ContinuationRecorder {
        ContinuationRecorder(script: script ?? self.script, takes: takes, scrollMode: scrollMode)
    }

    /// The words the text waits at, as a creator would read them.
    private func waiting(_ viewModel: PrompterViewModel, in recorder: ContinuationRecorder) -> String {
        recorder.words(at: viewModel.layoutAnchor?.place)
    }

    // MARK: - After a take

    /// Back from a part's review, a part saved to Photos (before decision A made that free, it marked the take shared) keeps the camera while
    /// the parts are apart; a video of one take that left Cue goes to Takes.
    @Test func aSavedPartIsNeverTheVideoDone() async throws {
        let recorder = recorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        await viewModel.stopRecording()
        let first = try #require(recorder.takes.takes.first { $0.number == 1 })
        recorder.takes.markExported(first.id)
        viewModel.reviewingTake = recorder.takes.take(id: first.id)
        #expect(!viewModel.reviewedVideoIsDone, "a part saved while the parts are apart")
        await viewModel.disappear()
    }

    @Test func aWholeTakeThatLeftCueIsTheVideoDone() async {
        var whole = ContinuationData.take(1, of: script, until: nil)
        whole.isExported = true
        let recorder = recorder(script, takes: [whole])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        viewModel.reviewingTake = whole
        #expect(viewModel.reviewedVideoIsDone)
        await viewModel.disappear()
    }

    @Test func backFromTheReviewGoesOnWhereTheTakeStopped() async throws {
        let recorder = recorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0, "the first take starts at the top, with nothing said")
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        #expect(viewModel.reviewingTake == nil, "a part keeps the camera")
        viewModel.openLastTake()
        #expect(viewModel.reviewingTake?.number == 1)

        await viewModel.recordNextTake()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        #expect(viewModel.engine.offset > 0)

        // Recognition listens from that very word, and the take knows where it started.
        await Wait.until { viewModel.followsSpeech }
        await viewModel.recordButtonTapped()
        #expect(viewModel.speechTracker.position == viewModel.scriptWords.word(at: ContinuationData.place("Segunda parte", in: script)))
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        #expect(viewModel.placedText == nil, "the line goes once the text moves")
        await viewModel.stopRecording()
        let reading = try #require(recorder.takes.takes.first?.reading)
        #expect(recorder.words(at: reading.start) == "segunda parte o")
        #expect(Set(recorder.takes.takes.map(\.part)).count == 1, "one video")
        #expect(recorder.words(at: reading.end) == "terceira parte a")
        #expect(!viewModel.reviewStartsWithPick, "parts aren't versions to choose from")
        await viewModel.disappear()
    }

    /// New video: from the top, a video of its own; its next take goes on in it, and the first video keeps its takes.
    @Test func aNewVideoStartsAtTheTopAsAVideoOfItsOwn() async {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        let first = viewModel.recordingVideo?.video
        #expect(viewModel.offersNewVideo && viewModel.placedText == .continues)
        viewModel.startNewVideo()
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        #expect(viewModel.recordingVideo?.video != first && !viewModel.offersNewVideo, "nothing recorded in it yet")
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        let newest = recorder.takes.takes.max { $0.recordedAt < $1.recordedAt }
        #expect(newest?.part?.video == viewModel.startedVideo && newest?.part?.video != first)
        #expect(recorder.takes.takes.filter { $0.part?.video == first }.count == 2, "the first video keeps its two parts")
        await viewModel.disappear()
    }

    /// The first test of every stage: a script never recorded has only ⤒, as before.
    @Test func aScriptNeverRecordedHasOnlyTheTop() async {
        let recorder = recorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        #expect(!viewModel.offersNewVideo)
        await viewModel.disappear()
    }

    /// A part left out earlier: the text goes back to it, and the line says it is that part, not where the last take stopped.
    @Test func aPartLeftOutEarlierIsSaidSo() async {
        let parts = [
            ContinuationData.take(3, of: script, from: "Última parte", until: nil),
            ContinuationData.take(2, of: script, from: "Terceira parte", until: "Última parte"),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
        let recorder = recorder(takes: parts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .missingPart)
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        await viewModel.disappear()
    }

    @Test func wholeTakesStillOfferTheBestOne() async throws {
        let recorder = recorder(takes: [ContinuationData.take(1, of: script, until: nil)])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: nil)
        await viewModel.stopRecording()
        #expect(viewModel.reviewStartsWithPick)
        let video = recorder.takes.parts(of: try #require(recorder.takes.takes.first), script: script)
        #expect(!video.isInParts && video.parts.map(\.take.number) == [2] && video.missing.isEmpty)
        await viewModel.recordNextTake()
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0, "versions of the whole script: each one from the top")
        await viewModel.disappear()
    }

    @Test func retakeStartsWhereThatTakeDid() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        viewModel.reviewingTake = recorder.takes.takes.first
        await viewModel.retake()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .retake)
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        await Wait.until { viewModel.followsSpeech }
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        await viewModel.stopRecording()
        #expect(recorder.words(at: try #require(recorder.takes.takes.first?.reading).start) == "segunda parte o")
        await viewModel.recordNextTake()
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        await viewModel.disappear()
    }

    /// The first part again keeps the rest: it starts at the top, but not over.
    @Test func retakeOfTheFirstPartKeepsTheOthers() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        viewModel.reviewingTake = recorder.takes.takes.last
        await viewModel.retake()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        await Wait.until { viewModel.followsSpeech }
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        #expect(recorder.takes.takes.first?.part == twoParts[0].part)
        await viewModel.recordNextTake()
        #expect(viewModel.placedText == .continues, "the second part is already there")
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        await viewModel.disappear()
    }

    // MARK: - Opening the recorder

    /// Cue closed and opened again: the places are in the saved takes.
    @Test func aNewLaunchGoesOnFromTheSavedTakes() async throws {
        let directory = URL.temporaryDirectory.appending(path: "cue tests \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try LocalTakeRepository(directory: directory).saveTakes(twoParts)
        let recorder = recorder(takes: try LocalTakeRepository(directory: directory).loadTakes())
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        await viewModel.disappear()
    }

    /// The first words again are another try of the first part: the rest of the video stays.
    @Test func retakeOnAVideoInTakesOpensAtTheTop() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: script.id, mode: .selfie, startsAtTheTop: true))
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        viewModel.takesChanged()
        #expect(viewModel.placedText == nil, "asked for the top, it stays there")
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        let again = try #require(recorder.takes.takes.first)
        #expect(again.reading?.start == .top && again.part == twoParts[0].part)
        #expect(recorder.takes.parts(of: again, script: script).parts.map(\.take.number) == [3, 2])
        await viewModel.recordNextTake()
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        await viewModel.disappear()
    }

    @Test func aScriptAddedToAFreestyleSessionGoesOnToo() async {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: nil, mode: .selfie, platform: script.platform))
        #expect(viewModel.placedText == nil)
        viewModel.attach(script)
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        await viewModel.disappear()
    }

    // MARK: - What changes while the text waits

    @Test func aDeletedTakeGivesItsPlaceBackAndUndoTakesItAgain() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        let removed = try #require(recorder.takes.remove(twoParts[0].id))
        viewModel.takesChanged()
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        let first = try #require(recorder.takes.remove(twoParts[1].id))
        viewModel.takesChanged()
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        recorder.takes.restore(first)
        recorder.takes.restore(removed)
        viewModel.takesChanged()
        #expect(viewModel.placedText == .continues)
        await viewModel.disappear()
    }

    @Test func eachNetworkIsAVideoOfItsOwn() async {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.setPlatform(.shorts)
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        viewModel.setPlatform(script.platform)
        #expect(viewModel.placedText == .continues)
        await viewModel.disappear()
    }

    /// A finger on the text decides, and nothing takes the place back.
    @Test func whereTheCreatorPutsTheTextWins() async throws {
        let recorder = recorder(takes: twoParts, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.drag(by: 3 * viewModel.lineHeight)
        #expect(viewModel.placedText == nil && viewModel.continuationNote == nil)
        let offset = viewModel.engine.offset
        recorder.takes.delete(twoParts[0].id)
        viewModel.takesChanged()
        #expect(viewModel.engine.offset == offset)
        let onTheLine = try #require(viewModel.wordOnTheGuide())
        await viewModel.recordButtonTapped()
        await viewModel.stopRecording()
        let start = try #require(recorder.takes.takes.first?.reading?.start)
        #expect(try #require(viewModel.currentWords()).word(at: start) == onTheLine)
        await viewModel.disappear()
    }

    @Test func backToTheTopIsAnotherTryOfTheFirstPart() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.rewind()
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        let again = try #require(recorder.takes.takes.first)
        #expect(again.reading?.start == .top && again.part == twoParts[0].part)
        await viewModel.disappear()
    }

    // MARK: - The place on screen

    /// A larger font, a wider box, a rotation: the same word, on another line.
    @Test(arguments: [ScrollMode.voice, .steady])
    func theWordStaysOnTheLineWhenTheTextWrapsAgain(_ scrollMode: ScrollMode) async throws {
        let recorder = recorder(takes: twoParts, scrollMode: scrollMode)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        let words = try #require(viewModel.currentWords())
        let wanted = words.word(at: ContinuationData.place("Terceira parte", in: script))
        var offsets: Set<Double> = []
        for wordsPerLine in [5, 3, 8] {
            recorder.layOut(viewModel, wordsPerLine: wordsPerLine)
            #expect(abs(try #require(viewModel.wordOnTheGuide()) - wanted) <= 1, "\(wordsPerLine) words to a line")
            offsets.insert(viewModel.engine.offset)
        }
        #expect(offsets.count == 3, "the word was followed, not the offset")
        // Voice to Steady and back, before anything moves.
        viewModel.setScrollMode(scrollMode == .voice ? .steady : .voice)
        viewModel.scrollModeChanged()
        #expect(viewModel.placedText == .continues)
        #expect(abs(try #require(viewModel.wordOnTheGuide()) - wanted) <= 1)
        await viewModel.disappear()
    }

    /// As a take starts the box narrows and its lines wrap again: Steady waits for that, then scrolls from the same word.
    @Test func steadyWaitsForTheBoxToNarrow() async throws {
        let recorder = recorder(takes: twoParts, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        let words = try #require(viewModel.currentWords())
        let wanted = words.word(at: ContinuationData.place("Terceira parte", in: script))
        await viewModel.recordButtonTapped()
        let before = viewModel.engine.offset
        recorder.run(viewModel, for: 0.2)
        #expect(viewModel.engine.offset == before)
        recorder.layOut(viewModel, wordsPerLine: 4)
        #expect(viewModel.engine.offset > before, "the same word is further down in the narrower box")
        #expect(abs(try #require(viewModel.wordOnTheGuide()) - wanted) <= 1)
        let narrowed = viewModel.engine.offset
        recorder.run(viewModel, for: 0.5)
        #expect(viewModel.engine.offset > narrowed && viewModel.placedText == nil)
        await viewModel.disappear()
    }

    /// Nothing holds a take that starts at the top: it scrolls from the first frame, as always.
    @Test func aTakeFromTheTopScrollsAtOnce() async {
        let recorder = recorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        #expect(viewModel.layoutAnchor == nil)
        recorder.run(viewModel, for: 0.1)
        #expect(viewModel.engine.offset > 0)
        await viewModel.disappear()
    }

    @Test func theCountdownLeavesTheTextWhereItWaits() async {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.session.camera.countdown = .three
        await viewModel.recordButtonTapped()
        #expect(viewModel.countdown == 3)
        viewModel.cancelCountdown()
        #expect(viewModel.placedText == .continues)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        await viewModel.disappear()
    }

    /// The last line left to read is also where the text ends: it doesn't jump back to the top as a read script does.
    @Test func goingOnFromTheLastLineDoesntStartOver() async throws {
        let short = ContinuationData.script("Um dois três quatro cinco.\n\nSeis sete oito nove dez.", language: nil)
        let recorder = recorder(short, takes: [ContinuationData.take(1, of: short, until: "Seis sete")])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .continues && viewModel.engine.isAtEnd)
        await viewModel.recordButtonTapped()
        #expect(viewModel.engine.isAtEnd && viewModel.isPlaying)
        await recorder.read(viewModel, from: "Seis sete", until: nil)
        await viewModel.stopRecording()
        let reading = try #require(recorder.takes.takes.first?.reading)
        #expect(reading.start == ContinuationData.place("Seis sete", in: short) && reading.end == ContinuationData.place(nil, in: short))
        await viewModel.disappear()
    }

    @Test func studioStartsAtTheTopAndSelfieWhereTheTakesStopped() async {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: script.id, mode: .studio))
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == nil && viewModel.engine.offset == 0)
        viewModel.jump(lines: 2)
        await viewModel.switchMode(to: .selfie)
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .continues, "moving Studio's text decides nothing here")
        await viewModel.switchMode(to: .studio)
        #expect(viewModel.placedText == nil && viewModel.continuationNote == nil)
        await viewModel.switchMode(to: .selfie)
        #expect(viewModel.placedText == .continues, "Selfie keeps its place, and why it was there")
        await viewModel.disappear()
    }

    // MARK: - What the creator is told

    /// A part records in the video's format: its first part's frame, resolution and frame rate, whatever the Creator Setup says. No network
    /// setup is offered meanwhile, so the line shows at once (decision D).
    @Test func aPartRecordsInTheVideosFormat() async {
        let parts = twoParts.map { take in
            var take = take
            take.aspect = .landscape
            take.frameRate = .fps60
            return take
        }
        let recorder = recorder(takes: parts)
        defer { recorder.tearDown() }
        recorder.preferences.camera.aspect = .square
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(!viewModel.showsRecommendation && viewModel.continuationNote == .continues)
        #expect(viewModel.session.camera.aspect == .landscape && viewModel.session.camera.frameRate == .fps60)
        await viewModel.recordButtonTapped()
        #expect(viewModel.continuationNote == nil)
        await viewModel.stopRecording()
        await viewModel.disappear()
    }

    /// Another network while a video is in parts is a video of its own: the toast says so, and Back returns to the parts (decision C).
    @Test func changingTheNetworkMidVideoSaysSo() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.setPlatform(.shorts)
        #expect(recorder.toast.message == "\(Platform.shorts.label) is a video of its own")
        try #require(recorder.toast.action).perform()
        #expect(viewModel.platform == script.platform && viewModel.placedText == .continues)
        await viewModel.disappear()
    }

    @Test func changingTheNetworkOfAFreshScriptSaysNothing() async {
        let recorder = recorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.setPlatform(.shorts)
        #expect(recorder.toast.message == nil)
        await viewModel.disappear()
    }

    // MARK: - Rehearsing

    /// Play without recording is a rehearsal: Record starts where it started, as the text waited there (decision H).
    @Test func recordAfterARehearsalStartsWhereTheRehearsalDid() async {
        let recorder = recorder(takes: twoParts, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        viewModel.play()
        recorder.run(viewModel, for: 4)
        viewModel.pause()
        #expect(viewModel.placedText == nil, "the rehearsal moved the text")
        await viewModel.recordButtonTapped()
        #expect(recorder.words(at: viewModel.takeReading?.start) == "terceira parte a")
        await viewModel.stopRecording()
        await viewModel.disappear()
    }

    /// A finger on the text during a rehearsal decides instead.
    @Test func aRehearsalTheCreatorMovedStartsWhereTheyPutIt() async {
        let recorder = recorder(takes: twoParts, scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        viewModel.play()
        recorder.run(viewModel, for: 2)
        viewModel.drag(by: -300)
        viewModel.pause()
        await viewModel.recordButtonTapped()
        #expect(recorder.words(at: viewModel.takeReading?.start) != "terceira parte a")
        await viewModel.stopRecording()
        await viewModel.disappear()
    }

    /// Filling a part left out earlier renumbers the ones after it: the order is the script's (decision J).
    @Test func fillingAMissingPartRenumbersTheOnesAfter() async throws {
        let takes = [
            ContinuationData.take(2, of: script, from: "Terceira parte", until: "Última parte"),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
        let recorder = recorder(takes: takes)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        let words = try #require(viewModel.currentWords())
        let third = words.word(at: ContinuationData.place("Terceira parte", in: script))
        #expect(try #require(viewModel.partsInCamera).part(startingAt: third).number == 2)
        viewModel.askedPart = ContinuationData.place("Segunda parte", in: script)
        viewModel.putTextWhereTheTakesStopped()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        #expect(viewModel.recordingPart?.number == 2 && viewModel.recordingPart?.isAgain == false)
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        await viewModel.stopRecording()
        #expect(try #require(viewModel.partsInCamera).part(startingAt: third).number == 3)
        await viewModel.disappear()
    }

    // MARK: - The length goal is the video's

    private func tiktok() -> Script {
        TestData.script(text: ContinuationData.portuguese, platform: .tiktok, language: .portugueseBrazil)
    }

    /// Part 1 (from the top) stopped inside the script at 0:40: a part, never asked to be 1:00.
    @Test func stoppingMidScriptNeverWarns() async {
        let script = tiktok()
        let recorder = recorder(script)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        viewModel.recordingSeconds = 40
        #expect(viewModel.monetizationChip != nil, "the chip counts toward the video's goal")
        await viewModel.recordButtonTapped()
        #expect(!viewModel.showsStopWarning && !viewModel.isRecording)
        await viewModel.disappear()
    }

    /// The last part reaches the script's end with the video at 0:52: "8s short of 1:00".
    @Test func aLastPartShortOfTheGoalWarnsAtTheEnd() async {
        let script = tiktok()
        var first = ContinuationData.take(1, of: script, until: "Segunda parte")
        first.duration = 30
        let recorder = recorder(script, takes: [first])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, from: "Segunda parte", until: nil)
        // Set after the reading: the recording's own clock ticks while the test reads.
        viewModel.recordingSeconds = 22
        #expect(viewModel.videoSeconds == 52)
        // The script's end asks by itself ("Stop when script ends"); else Stop does.
        if !viewModel.showsStopWarning { await viewModel.recordButtonTapped() }
        #expect(viewModel.showsStopWarning && viewModel.isRecording)
        #expect(viewModel.stopWarningTitle == "8s short of 1:00")
        await viewModel.stopAnyway()
        await viewModel.disappear()
    }

    /// Three parts that make 1:05: the goal is met on the last one, and nothing is asked.
    @Test func theChipCountsTheWholeVideo() async {
        let script = tiktok()
        var first = ContinuationData.take(1, of: script, until: "Segunda parte")
        var second = ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte")
        (first.duration, second.duration) = (25, 20)
        let recorder = recorder(script, takes: [second, first])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        viewModel.recordingSeconds = 20
        await recorder.read(viewModel, from: "Terceira parte", until: nil)
        #expect(viewModel.monetizationChip == "Length goal met · 1:00")
        await viewModel.recordButtonTapped()
        #expect(!viewModel.showsStopWarning && !viewModel.isRecording)
        await viewModel.disappear()
    }

    /// The whole script in one take, 0:48 at its end: asked, as always.
    @Test func aWholeTakeShortOfTheGoalWarnsAsBefore() async {
        let recorder = recorder(tiktok())
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: nil)
        // Set after the reading: the recording's own clock ticks while the test reads.
        viewModel.recordingSeconds = 48
        if !viewModel.showsStopWarning { await viewModel.recordButtonTapped() }
        #expect(viewModel.showsStopWarning && viewModel.stopWarningTitle == "12s short of 1:00")
        await viewModel.stopAnyway()
        await viewModel.disappear()
    }

    @Test func theFirstPartsBeforeATakeAreTheVideos() {
        let parts = [(start: 0, seconds: 25.0), (start: 57, seconds: 20.0), (start: 111, seconds: 18.0)]
        #expect(VideoLengthGoal.secondsBefore(111, parts: parts) == 45)
        #expect(VideoLengthGoal.secondsBefore(0, parts: parts) == 0, "a take from the top records the video again")
        #expect(VideoLengthGoal.secondsBefore(57, parts: parts) == 25, "a retake of part 2 counts only part 1")
    }

    // MARK: - Parts in the camera

    /// A part stopped inside the script keeps the camera, the card saying it is in, Voice or Steady; one that reads to the end opens its review.
    @Test(arguments: [ScrollMode.voice, .steady])
    func aPartStoppedInsideTheScriptStaysOnTheCamera(_ mode: ScrollMode) async {
        let recorder = recorder(scrollMode: mode)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        if mode == .voice { await recorder.read(viewModel, until: "Segunda parte") } else { recorder.scroll(viewModel, until: "Segunda parte") }
        await viewModel.stopRecording()
        recorder.layOut(viewModel)
        #expect(viewModel.reviewingTake == nil && !viewModel.isRecording)
        #expect(viewModel.placedText == .continues && viewModel.partsNote == .partIn(1))
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        await viewModel.disappear()
    }

    // MARK: - One recording, one take

    /// A drag or a jump back to read a sentence again inside the take: the take still ends where it got furthest, and stays a part.
    @Test(arguments: [ScrollMode.voice, .steady])
    func goingBackInsideATakeKeepsTheFurthestEnd(_ mode: ScrollMode) async throws {
        let recorder = recorder(scrollMode: mode)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        if mode == .voice { await recorder.read(viewModel, until: "Terceira parte") } else { recorder.scroll(viewModel, until: "Terceira parte") }
        viewModel.jump(lines: -6)
        viewModel.drag(by: 120)
        await viewModel.stopRecording()
        let reading = try #require(recorder.takes.takes.first?.reading)
        #expect(recorder.words(at: reading.end) == "terceira parte a")
        #expect(viewModel.reviewingTake == nil, "still a part: it didn't reach the end")
        await viewModel.disappear()
    }

    /// A drag forward past a paragraph, then reading on from there: the take covers both sides, and the stretch it jumped over is noted
    /// as skipped (a gap the video asks for later).
    @Test func aDragForwardSkipsWhatItPassedOver() async throws {
        let recorder = recorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        recorder.scroll(viewModel, until: "Segunda parte")
        viewModel.recordingSeconds += 1
        viewModel.drag(by: -10)
        let words = try #require(viewModel.currentWords())
        let script = try #require(viewModel.script)
        let third = words.word(at: ContinuationData.place("Terceira parte", in: script))
        for _ in 0..<400 {
            guard let word = viewModel.wordOnTheGuide(), word < third else { break }
            viewModel.drag(by: -10)
        }
        // The finger lets go: Steady goes on from there (while it is on the text, nothing else moves it).
        viewModel.dragEnded()
        viewModel.recordingSeconds += 1
        recorder.scroll(viewModel, until: "Última parte")
        viewModel.recordingSeconds += 1
        await viewModel.stopRecording()
        let reading = try #require(recorder.takes.takes.first?.reading)
        let skip = try #require(reading.skipped?.first)
        #expect(recorder.words(at: skip.from) == "segunda parte o")
        #expect(recorder.words(at: reading.end) == "ultima parte a")
        await viewModel.disappear()
    }

    /// A small drag forward while reading only follows the reading: nothing skipped.
    @Test func aSmallDragForwardSkipsNothing() async throws {
        let recorder = recorder(scrollMode: .steady)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        recorder.scroll(viewModel, until: "Segunda parte")
        viewModel.recordingSeconds += 1
        viewModel.drag(by: -4)
        viewModel.recordingSeconds += 1
        await viewModel.stopRecording()
        #expect(recorder.takes.takes.first?.reading?.skipped == nil)
        await viewModel.disappear()
    }

    /// Back to the top in the middle of a take, then the whole script read: one take, whole, from the top (its review opens).
    @Test func backToTheTopThenToTheEndIsOneWholeTake() async throws {
        let recorder = recorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, until: "Segunda parte")
        await viewModel.stopRecording()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        viewModel.rewind()
        viewModel.play()
        viewModel.recordingSeconds += 1
        await recorder.read(viewModel, until: nil)
        await viewModel.stopRecording()
        let second = try #require(recorder.takes.takes.first { $0.number == 2 }?.reading)
        #expect(viewModel.scriptWords.word(at: second.start) == 0, "it covers the top it went back to")
        #expect(viewModel.reviewingTake?.number == 2, "a whole take: its review opens")
        await viewModel.disappear()
    }

    @Test func afterAPartTheLineSaysItIsInAndTheStripShowsTheRest() async throws {
        let recorder = recorder(takes: [ContinuationData.take(1, of: script, until: "Segunda parte")])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        let parts = try #require(viewModel.partsInCamera)
        #expect(parts.segments.map(\.isRecorded) == [true, false] && !parts.isWhole)
        #expect(viewModel.partsNote == .partIn(1))
        await viewModel.disappear()
    }

    @Test func theRecordingTitleNamesThePartNeverTheTake() async {
        let recorder = recorder(takes: [ContinuationData.take(1, of: script, until: "Segunda parte")])
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        await viewModel.recordButtonTapped()
        #expect(viewModel.recordingPart?.number == 2 && viewModel.recordingPart?.isAgain == false)
        await viewModel.stopRecording()
        await viewModel.disappear()
    }

    /// A whole take of a fresh script is the camera as it always was: no strip, no part, "Take 1".
    @Test func aFreshScriptHasNoParts() async {
        let recorder = recorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.partsInCamera == nil && viewModel.partsNote == nil)
        await viewModel.recordButtonTapped()
        #expect(viewModel.recordingPart == nil)
        await viewModel.stopRecording()
        await viewModel.disappear()
    }

    @Test func redoThisPartReopensAtThePartsStart() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(viewModel.partsNote == .partIn(2))
        viewModel.redoThisPart()
        recorder.layOut(viewModel)
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        await viewModel.recordButtonTapped()
        #expect(viewModel.recordingPart?.number == 2 && viewModel.recordingPart?.isAgain == true)
        await recorder.read(viewModel, from: "Segunda parte", until: "Terceira parte")
        await viewModel.stopRecording()
        await viewModel.recordNextTake()
        recorder.layOut(viewModel)
        #expect(viewModel.partsNote == .redone(2))
        let video = recorder.takes.parts(of: try #require(recorder.takes.takes.first), script: script)
        #expect(video.parts.count == 2 && video.parts[1].tries.count == 1, "the first try stays in Takes")
        await viewModel.disappear()
    }

    @Test func aVideoWithNothingLeftOffersDoneEditVideo() async throws {
        let whole = twoParts + [ContinuationData.take(3, of: script, from: "Terceira parte", until: nil)]
        let recorder = recorder(takes: whole)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        recorder.layOut(viewModel)
        #expect(try #require(viewModel.partsInCamera).isWhole)
        #expect(viewModel.partsNote == .allIn(3))
        viewModel.editTheVideo()
        #expect(viewModel.reviewOpensEditor && viewModel.reviewingTake?.number == 3)
        await viewModel.disappear()
    }

    // MARK: - Other ways in

    /// "Record another" on the watch and the Remote's red button, from the review.
    @Test func anotherDevicesNextTakeGoesOnToo() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        viewModel.reviewingTake = recorder.takes.takes.first
        await viewModel.recordFromAnotherDevice()
        #expect(viewModel.isRecording && viewModel.reviewingTake == nil)
        await viewModel.stopRecording()
        #expect(recorder.words(at: try #require(recorder.takes.takes.first?.reading).start) == "terceira parte a")
        await viewModel.disappear()
    }

    /// The recorder over the editor: the next part, and a clip from the top is still of the video being edited.
    @Test func aClipForTheEditIsOfItsVideo() async throws {
        let recorder = recorder(takes: twoParts)
        defer { recorder.tearDown() }
        let launch = PrompterLaunch(scriptID: script.id, mode: .selfie, platform: script.platform, editedTakeID: twoParts[1].id)
        let viewModel = await recorder.open(launch)
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .continues)
        viewModel.rewind()
        await viewModel.recordButtonTapped()
        await viewModel.stopRecording()
        let clip = try #require(recorder.takes.takes.first)
        #expect(clip.reading?.start == .top && clip.part == twoParts[1].part)
        await viewModel.disappear()
    }

    // MARK: - A part asked for

    /// Two parts missing: Before you edit's Record on the later one opens there, not at the first gap `TakeParts.next` gives; once that take
    /// is in, the other gap is next.
    @Test func aPartAskedForOpensThereFromOutside() async throws {
        let parts = [
            ContinuationData.take(2, of: script, from: "Última parte", until: nil),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
        let recorder = recorder(takes: parts)
        defer { recorder.tearDown() }
        let video = parts[0].videoKey.video
        let launch = PrompterLaunch(
            scriptID: script.id, mode: .selfie, video: video, part: ContinuationData.place("Terceira parte", in: script)
        )
        let viewModel = await recorder.open(launch)
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .missingPart)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        viewModel.takesChanged()
        #expect(waiting(viewModel, in: recorder) == "terceira parte a", "it stays at the part asked for")
        await viewModel.recordButtonTapped()
        await recorder.read(viewModel, from: "Terceira parte", until: "Última parte")
        await viewModel.stopRecording()
        let take = try #require(recorder.takes.takes.first)
        #expect(take.videoKey.video == video)
        await viewModel.recordNextTake()
        recorder.layOut(viewModel)
        #expect(viewModel.placedText == .missingPart)
        #expect(waiting(viewModel, in: recorder) == "segunda parte o")
        await viewModel.disappear()
    }

    /// The same from a take's review (Before you edit opened there): the camera for that take's video, at the part asked for.
    @Test func aPartAskedForFromTheReviewOpensThere() async {
        let parts = [
            ContinuationData.take(2, of: script, from: "Última parte", until: nil),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
        let recorder = recorder(takes: parts)
        defer { recorder.tearDown() }
        let viewModel = await recorder.open(PrompterLaunch(scriptID: script.id, mode: .selfie, reviewTakeID: parts[1].id))
        #expect(viewModel.reviewingTake?.id == parts[1].id)
        await viewModel.recordPart(at: ContinuationData.place("Terceira parte", in: script))
        recorder.layOut(viewModel)
        #expect(viewModel.reviewingTake == nil)
        #expect(viewModel.placedText == .missingPart)
        #expect(waiting(viewModel, in: recorder) == "terceira parte a")
        #expect(viewModel.recordingVideo?.video == parts[1].videoKey.video)
        await viewModel.disappear()
    }
}
