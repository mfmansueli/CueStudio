//
//  TakePartsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A script recorded in parts (`TakeParts`): which takes play and in what order, what is missing, and where the next take starts. The owner's
/// scenarios of 16 and 17/12/2026, without a recorder.
@Suite("TakeParts")
struct TakePartsTests {
    private let script = ContinuationData.script()

    /// The words the next take starts with, given the takes oldest first; "the top" when nothing is left to go on from.
    private func next(_ takes: [Take], in script: Script? = nil) -> String {
        let script = script ?? self.script
        guard let newest = takes.last(where: { $0.part != nil }) else { return "the top" }
        let next = TakeParts(of: newest, among: takes.reversed(), script: script).next
        return ContinuationData.words(at: next?.start == .top ? nil : next?.start, in: script)
    }

    private func take(_ number: Int, from start: String? = nil, until stop: String?, heard: Bool = true) -> Take {
        ContinuationData.take(number, of: script, from: start, until: stop, heard: heard)
    }

    private func video(_ takes: [Take], in script: Script? = nil, isOn: Bool = true) throws -> TakeParts {
        TakeParts(of: try #require(takes.last), among: takes.reversed(), script: script ?? self.script, isOn: isOn)
    }

    private func numbers(_ video: TakeParts) -> [Int] { video.parts.map(\.take.number) }

    /// The four parts of the script, one take each.
    private var parts: [Take] {
        [
            take(1, until: "Segunda parte"), take(2, from: "Segunda parte", until: "Terceira parte"),
            take(3, from: "Terceira parte", until: "Última parte"), take(4, from: "Última parte", until: nil),
        ]
    }

    // MARK: - A stretch skipped inside a take

    /// A take that jumped over the second paragraph (a drag forward) and read on: it plays in two pieces, and the paragraph is missing.
    private func skipping(_ number: Int, until stop: String?) -> Take {
        var take = take(number, until: stop)
        take.reading?.skipped = [
            TakeReading.Skip(from: ContinuationData.place("Segunda parte", in: script), to: ContinuationData.place("Terceira parte", in: script))
        ]
        return take
    }

    @Test func aStretchSkippedInsideATakeIsMissing() throws {
        let video = try video([skipping(1, until: "Última parte")])
        #expect(video.isInParts && numbers(video) == [1, 1] && video.parts.map(\.piece) == [0, 1])
        #expect(Set(video.parts.map(\.id)).count == 2, "each piece is a part of its own")
        let starts = video.missing.filter(\.heldBy.isEmpty).map { ContinuationData.words(at: $0.start, in: script) }
        #expect(starts == ["segunda parte o", "ultima parte a"])
        #expect(abs(video.seconds.reduce(0, +) - video.parts[0].take.duration) < 0.001, "its length shared by its pieces")
    }

    @Test func theSkippedStretchRecordedLaterPlaysBetweenThePieces() throws {
        let video = try video([skipping(1, until: "Última parte"), take(2, from: "Segunda parte", until: "Terceira parte")])
        #expect(numbers(video) == [1, 2, 1])
        #expect(video.missing.filter(\.heldBy.isEmpty).map { ContinuationData.words(at: $0.start, in: script) } == ["ultima parte a"])
    }

    // MARK: - On and on

    @Test func aScriptRecordedInFourTakesGoesOnPartByPart() {
        #expect(next([]) == "the top")
        #expect(next(Array(parts.prefix(1))) == "segunda parte o")
        #expect(next(Array(parts.prefix(2))) == "terceira parte a")
        #expect(next(Array(parts.prefix(3))) == "ultima parte a")
        #expect(next(parts) == "the top", "read to its end")
    }

    @Test func itSaysWhichTakeItComesAfter() throws {
        let video = try video(Array(parts.prefix(3)))
        #expect(video.next?.takeBefore == 3 && video.isInParts && !video.nextFillsAGap)
        #expect(video.next?.opening == "Última parte: a montagem.")
    }

    @Test func aTakeStoppedInsideASentenceGoesBackToItsStart() {
        #expect(next([take(1, until: "caderno azul")]) == "eu anoto a")
        #expect(next([take(1, until: "caderno azul", heard: false)]) == "eu anoto a")
    }

    @Test func aFalseStartLeavesThePlaceWhereItWas() {
        #expect(next([parts[0], take(2, from: "Segunda parte", until: "parte: o cenário")]) == "segunda parte o")
        // The text never moved.
        #expect(next([parts[0], take(2, from: "Segunda parte", until: "Segunda parte")]) == "segunda parte o")
    }

    /// "…antes de continuar" closes three parts: each stop is its own place.
    @Test func repeatedSentencesKeepTheirPlaces() {
        let second = take(2, from: "Segunda parte", until: "Terceira parte")
        #expect(second.reading?.end != parts[0].reading?.end)
        #expect(next([parts[0], second]) == "terceira parte a")
    }

    // MARK: - Retakes, deletes, starting over

    /// Redo this part, stopped earlier than the first try: the redo is the part (the first try one of its tries), and the words it didn't reach
    /// are what comes next. Deleting the redo gives the part back to the first try. On 18/12/2026 on the iPhone 15 Pro the longer first try
    /// played and the camera went on after it, while the card said "Part 2 redone".
    @Test func aRedoThatStopsEarlierStandsAndAsksForTheRest() throws {
        let first = take(1, until: "Segunda parte")
        let tried = take(2, from: "Segunda parte", until: "Terceira parte")
        var redo = take(3, from: "Segunda parte", until: "O fundo verde")
        redo.part?.redoes = tried.id
        let takes = [first, tried, redo]
        let parts = try video(takes)
        #expect(numbers(parts) == [1, 3])
        #expect(parts.parts.last?.tries.map(\.number) == [2])
        #expect(next(takes) == "o fundo verde")
        #expect(numbers(try video([first, tried])) == [1, 2], "without the redo, the first try is the part again")
    }

    @Test func aRetakeOfAnEarlierPartGoesOnAfterTheLast() {
        #expect(next(Array(parts.prefix(3)) + [take(4, until: "Segunda parte")]) == "ultima parte a")
        #expect(TakeParts.start(of: parts[0], in: script) == nil, "the top")
        #expect(ContinuationData.words(at: TakeParts.start(of: parts[1], in: script), in: script) == "segunda parte o")
    }

    @Test func deletingTheLastPartGoesBackToItsStartAndUndoForward() {
        #expect(next(Array(parts.prefix(2))) == "terceira parte a")
        #expect(next(Array(parts.prefix(1))) == "segunda parte o")
    }

    @Test func aMissingPartIsOfferedOnceTheEndIsReached() throws {
        #expect(next([parts[0], parts[2]]) == "ultima parte a")
        let gone = try video([parts[0], parts[2], parts[3]]).next
        #expect(ContinuationData.words(at: gone?.start, in: script) == "segunda parte o")
        #expect(gone?.takeBefore == 1)
        #expect(try video([parts[0], parts[2], parts[3]]).nextFillsAGap)
        #expect(try !video([parts[0], parts[2]]).nextFillsAGap)
    }

    @Test func aNewVideoOfTheScriptLeavesTheOldTakesOut() throws {
        let again = ContinuationData.take(5, of: script, until: "Eu gravo perto", video: UUID())
        #expect(next(Array(parts.prefix(3)) + [again]) == "eu gravo perto")
        #expect(numbers(try video(parts.prefix(3) + [again])) == [5])
        let old = TakeParts(of: parts[0], among: parts + [again], script: script)
        #expect(numbers(old) == [1, 2, 3, 4], "and the other way round")
    }

    // MARK: - Whole takes

    @Test func wholeTakesAlwaysStartAtTheTop() throws {
        let whole = take(1, until: nil)
        #expect(next([whole]) == "the top")
        #expect(try video([whole]).isInParts == false)
        #expect(next([whole, take(2, until: nil)]) == "the top")
        // Another whole run abandoned half way, through Retake or from the top.
        #expect(next([whole, take(2, until: "Terceira parte")]) == "the top")
        #expect(next([whole, take(2, until: "Terceira parte")]) == "the top")
        // A few words short of the end.
        #expect(next([take(1, until: "sua primeira ideia")]) == "the top")
        #expect(next([take(1, until: "Agora me conta", heard: false)]) == "the top")
    }

    /// The editor's recorder over a whole take, for a three-second pickup: the take already has what follows it, and the pickup stays a clip
    /// of that edit, never a part that takes the whole take apart.
    @Test func aPickupOverAWholeTakeLeadsToTheTop() throws {
        let whole = take(1, until: nil)
        var pickup = take(2, from: "Terceira parte", until: "Eu não tento")
        pickup.reading?.isForEdit = true
        #expect(next([whole, pickup]) == "the top")
        #expect(try !video([whole, pickup]).isInParts)
    }

    @Test func takesFromBeforeCountOnlyWhenWhole() {
        let whole = ContinuationData.oldTake(1, of: script, share: 0.8), part = ContinuationData.oldTake(1, of: script, share: 0.3)
        #expect(next([whole]) == "the top" && next([part]) == "the top")
        // A part recorded after an old whole take goes on from it (M11): the old take doesn't stand for the video any more.
        #expect(next([whole, take(2, until: "Segunda parte")]) == "segunda parte o")
        #expect(next([part, take(2, until: "Segunda parte")]) == "segunda parte o")
        // An old whole take recorded after the part still stands for the video; trimmed in Quick edit, it is still the recording it was.
        var trimmed = ContinuationData.oldTake(3, of: script, share: 0.8)
        #expect(next([take(2, until: "Segunda parte"), trimmed]) == "the top")
        trimmed.edit = TakeEdit(sourceDuration: trimmed.duration, aspect: .portrait)
        trimmed.duration = 5
        #expect(next([take(2, until: "Segunda parte"), trimmed]) == "the top")
    }

    // MARK: - An edited script

    private func edited(_ old: String, _ new: String) -> Script {
        var script = script
        script.text = script.text.replacingOccurrences(of: old, with: new)
        script.version += 1
        return script
    }

    /// Words written into a recorded part of a video in parts are missing (M9): the part plays around them, Record what's left asks for them.
    @Test func wordsWrittenIntoARecordedPartAreMissing() throws {
        let script = edited("caderno azul,", "caderno azul, depois releio tudo com calma e com muita atenção,")
        let video = try video(Array(parts.prefix(2)), in: script)
        let open = video.missing.filter(\.heldBy.isEmpty).map { ContinuationData.words(at: $0.start, in: script) }
        #expect(open.first == "eu anoto a", "the whole sentence")
        #expect(numbers(video) == [1, 1, 2])
        // Recorded later, it plays between the pieces.
        var gap = ContinuationData.take(3, of: script, from: "Eu anoto a minha", until: "Se a ideia")
        gap.part = video.parts[0].take.part
        let filled = try self.video(Array(parts.prefix(2)) + [gap], in: script)
        #expect(numbers(filled) == [1, 3, 1, 2])
        #expect(filled.missing.filter(\.heldBy.isEmpty).map { ContinuationData.words(at: $0.start, in: script) } == ["terceira parte a"])
        // A first part alone is a part too.
        #expect(try self.video([parts[0]], in: script).missing.contains { ContinuationData.words(at: $0.start, in: script) == "eu anoto a" })
        // A whole take is never taken apart by an edit of its script.
        let whole = try self.video([take(1, until: nil)], in: script)
        #expect(!whole.isInParts && whole.missing.isEmpty)
    }

    @Test func anEditedScriptKeepsThePlace() {
        let taken = Array(parts.prefix(1))
        #expect(next(taken, in: edited("Primeira parte: a ideia.", "Oi, gente! Primeira parte: a ideia.")) == "segunda parte o")
        #expect(next(taken, in: edited("sempre antes do café da manhã", "todo dia cedo")) == "segunda parte o")
        #expect(next(taken, in: edited("Segunda parte:", "Antes, um aviso. Segunda parte:")) == "antes um aviso")
        #expect(next(taken, in: edited("Segunda parte: o cenário. Eu gravo", "Vamos ao cenário. Eu gravo")) == "vamos ao cenario")
    }

    @Test func aRewrittenScriptStartsAtTheTop() {
        var rewritten = script
        rewritten.text = "Um texto novo, sobre outra coisa.\n\nNada do que foi lido continua aqui, nem uma frase sequer do roteiro de antes."
        rewritten.version += 1
        #expect(next(Array(parts.prefix(3)), in: rewritten) == "the top")
        #expect(TakeParts.start(of: parts[1], in: rewritten) == nil)
    }

    @Test func anEmptyScriptHasNoPlace() {
        var empty = script
        empty.text = "[pause]"
        #expect(next(parts, in: empty) == "the top")
    }

    // MARK: - The video

    @Test func theOrderIsTheScriptsNotTheRecordings() throws {
        let shuffled = [
            take(1, from: "Última parte", until: nil), take(2, until: "Segunda parte"),
            take(3, from: "Terceira parte", until: "Última parte"), take(4, from: "Segunda parte", until: "Terceira parte"),
        ]
        let video = try video(shuffled)
        #expect(numbers(video) == [2, 4, 3, 1])
        #expect(video.video == TakeVideoKey.firstVideo(of: script.id, platform: script.platform))
        #expect(video.missing.isEmpty && video.next == nil && video.unplaced.isEmpty)
        #expect(video.parts.allSatisfy { $0.tries.isEmpty && $0.reason == nil && $0.repeatedWords == 0 })
        for other in shuffled {
            #expect(TakeParts(of: other, among: shuffled, script: script) == video, "whichever of its takes is asked about")
        }
    }

    @Test func theTriesOfAPartLeaveOneAndSayWhy() throws {
        let early = take(5, from: "Segunda parte", until: "Tiro da mesa"), again = take(6, from: "Segunda parte", until: "Terceira parte")
        var video = try video(parts + [early])
        #expect(numbers(video) == [1, 2, 3, 4], "it stopped early")
        #expect(video.parts[1].tries.map(\.number) == [5] && video.parts[1].reason == .readToTheEnd)
        video = try self.video(parts + [early, again])
        #expect(numbers(video) == [1, 6, 3, 4])
        #expect(video.parts[1].tries.map(\.number) == [5, 2] && video.parts[1].reason == .newest)
        // A star, until a later try reads as much.
        var starred = parts
        starred[1].isBest = true
        starred[1].bestMarkedAt = again.recordedAt.addingTimeInterval(1)
        video = try self.video(starred + [early, again])
        #expect(video.parts[1].take.number == 2 && video.parts[1].reason == .picked)
        starred[1].bestMarkedAt = again.recordedAt.addingTimeInterval(-1)
        #expect(try self.video(starred + [early, again]).parts[1].take.number == 6)
        starred[1].bestMarkedAt = nil
        #expect(try self.video(starred + [early, again]).parts[1].take.number == 2, "a star from before its time was kept stays")
    }

    @Test func aTextThatOnlyScrolledNeverSaysWhatWasRead() throws {
        let whole = take(2, from: "Segunda parte", until: "Terceira parte", heard: false)
        let early = take(3, from: "Segunda parte", until: "Tiro da mesa", heard: false)
        let video = try video([parts[0], whole, early])
        #expect(numbers(video) == [1, 2] && video.parts[1].tries.map(\.number) == [3] && video.parts[1].reason == nil)
    }

    @Test func aJoinThatRepeatsHalfASentenceCountsItsWords() throws {
        let first = take(1, until: "caderno azul"), second = take(2, from: "Eu anoto", until: "Segunda parte")
        let video = try video([first, second])
        #expect(numbers(video) == [1, 2])
        #expect(video.parts[1].repeatedWords == ScriptWords.tokens(in: "Eu anoto a minha em um", language: script.language).count)
    }

    // MARK: - A whole take, then only its middle (decision F)

    /// The script's word where `phrase` starts.
    private func word(_ phrase: String) -> Int {
        ScriptWords(text: script.text, language: script.language).word(at: ContinuationData.place(phrase, in: script))
    }

    @Test func aWholeTakeThenOnlyItsMiddlePlaysTheMiddleOnce() throws {
        let whole = take(1, until: nil), middle = take(2, from: "Segunda parte", until: "Terceira parte")
        let video = try video([whole, middle])
        #expect(numbers(video) == [1, 2, 1])
        #expect(video.parts[0].words == 0..<word("Segunda parte") && video.parts[2].words?.lowerBound == word("Terceira parte"))
        #expect(video.parts[0].spoken != nil && video.parts[2].spoken != nil, "the editor cuts the whole take at the words heard in it")
        #expect(video.missing.isEmpty && video.next == nil)
    }

    /// QA 19/12/2026 (video 7): Takes said "3 parts · 1:13" for a 0:56 take and a 0:17 middle. The whole take read the middle too, so its
    /// pieces share its length with it: the video is the whole take less its middle, plus the take that redid it.
    @Test func aRedoneMiddleCountsOnce() throws {
        let whole = take(1, until: nil), middle = take(2, from: "Segunda parte", until: "Terceira parte")
        let video = try video([whole, middle])
        let words = try video.parts.map { try #require($0.words).count }
        let kept = Double(words[0] + words[2]), read = Double(words.reduce(0, +))
        let expected = whole.duration * kept / read + middle.duration
        #expect(abs(video.seconds.reduce(0, +) - expected) < 0.001)
        #expect(video.seconds[1] == middle.duration)
    }

    /// Parts that go on one from another play whole: each its take's length.
    @Test func partsOneAfterAnotherPlayTheirTakesWhole() throws {
        let video = try video(parts)
        #expect(video.seconds == video.parts.map(\.take.duration))
    }

    @Test func aWholeTakeStarredAfterTheMiddleStaysWhole() throws {
        var whole = take(1, until: nil)
        let middle = take(2, from: "Segunda parte", until: "Terceira parte")
        whole.isBest = true
        whole.bestMarkedAt = middle.recordedAt.addingTimeInterval(1)
        let video = try video([whole, middle])
        #expect(!video.isInParts, "the whole take plays alone, the middle one of its tries")
        whole.bestMarkedAt = middle.recordedAt.addingTimeInterval(-1)
        #expect(numbers(try self.video([whole, middle])) == [1, 2, 1], "starred before: the middle was redone since")
    }

    /// Only a passage inside, with words of the whole take on both sides: a try from the top, or of the end, is a try of the part.
    @Test func aTryFromTheSameStartOrToTheSameEndIsATry() throws {
        let whole = take(1, until: nil)
        #expect(!(try video([whole, take(2, until: "Terceira parte")])).isInParts)
        #expect(!(try video([whole, take(2, from: "Terceira parte", until: nil)])).isInParts)
        let older = take(1, from: "Segunda parte", until: "Terceira parte"), newerWhole = take(2, until: nil)
        #expect(numbers(try video([older, newerWhole])) == [2], "a middle older than the whole take is one of its tries")
    }

    @Test func whatIsMissingHasItsPlaceAndItsWords() throws {
        let video = try video([parts[1], parts[3]])
        #expect(numbers(video) == [2, 4])
        #expect(video.missing.map(\.position) == [0, 1] && video.missing.map(\.takeBefore) == [nil, 2])
        #expect(video.missing.map(\.opening) == ["Primeira parte: a ideia.", "Terceira parte: a gravação."])
        #expect(video.missing.allSatisfy { $0.heldBy.isEmpty })
        #expect(video.next?.start == .top && video.nextFillsAGap, "nothing after the newest take: the first words missing")
    }

    /// A retry that began a sentence later loses that sentence: it says which take has it, and never asks for it again.
    @Test func wordsAnotherTakeHasAreNotMissing() throws {
        let first = take(1, until: "Segunda parte"), later = take(2, from: "Todo vídeo bom", until: "Eu gravo perto")
        let video = try video([first, later])
        #expect(!video.isInParts)
        #expect(video.missing.first?.heldBy.map(\.number) == [1])
        #expect(ContinuationData.words(at: video.next?.start, in: script) == "eu gravo perto")
    }

    /// The first test of every stage: someone who records whole takes has the app of before.
    @Test func wholeTakesAreNeverPutTogether() throws {
        let whole = [take(1, until: nil), take(2, until: nil), take(3, until: "Segunda parte")]
        for asked in whole {
            let video = TakeParts(of: asked, among: whole, script: script)
            #expect(!video.isInParts && video.parts.map(\.take) == [asked] && video.parts[0].tries.isEmpty)
            #expect(video.next == nil && video.missing.isEmpty)
        }
    }

    @Test func everythingElseStandsAlone() throws {
        func alone(_ take: Take, among takes: [Take], isOn: Bool = true) -> Bool {
            let video = TakeParts(of: take, among: takes, script: script, isOn: isOn)
            return video.parts.map(\.take) == [take] && !video.isInParts && video.missing.isEmpty && video.next == nil
        }
        #expect(alone(parts[1], among: parts, isOn: false), "the switch off")
        let old = ContinuationData.oldTake(9, of: script, share: 0.3)
        #expect(alone(old, among: parts + [old]), "from before takes noted their video")
        #expect(numbers(try video([old] + parts)) == [1, 2, 3, 4], "and never grouped with the new ones")
        var freestyle = TestData.take(scriptID: nil, number: 1)
        freestyle.part = TakePart(video: ContinuationData.video, number: 1)
        var second = TestData.take(scriptID: nil, number: 2)
        second.part = TakePart(video: ContinuationData.video, number: 2)
        #expect(alone(freestyle, among: [second, freestyle]), "without a script")
        var elsewhere = parts[1]
        elsewhere.platform = .tiktok
        let otherNetwork = try video([parts[0], elsewhere])
        #expect(!alone(elsewhere, among: [parts[0], elsewhere]) && numbers(otherNetwork) == [2], "another network")
    }

    /// A part rewritten since keeps its place, and says it reads other words now.
    @Test func aRewrittenPartKeepsItsPlaceButNotInSilence() throws {
        let rewritten = edited(
            String(script.text.split(separator: "\n\n")[1]),
            "Uma mudança completa. Hoje falo sobre equipamento barato, microfone de lapela e tripé, coisas que qualquer pessoa encontra."
        )
        let old = try video(parts, in: rewritten)
        #expect(numbers(old) == [1, 2, 3, 4] && old.unplaced.isEmpty && old.missing.isEmpty)
        #expect(old.parts.map(\.isRewritten) == [false, true, false, false])
        let touched = try video(parts, in: edited("sempre antes do café da manhã", "todo dia cedo"))
        #expect(touched.parts.allSatisfy { !$0.isRewritten }, "a few words changed")
    }

    @Test func aScriptThatIsGoneKeepsTheOrderOfItsTakes() {
        let shuffled = [parts[2], parts[0], parts[1]]
        #expect(numbers(TakeParts(of: parts[0], among: shuffled, script: nil)) == [1, 2, 3], "deleted")
        var other = script
        other.text = "Um texto novo, sobre outra coisa.\n\nNada do que foi lido continua aqui, nem uma frase sequer do roteiro de antes."
        other.version += 1
        let rewritten = TakeParts(of: parts[0], among: shuffled, script: other)
        #expect(numbers(rewritten) == [1, 2, 3], "all of it rewritten")
        #expect(rewritten.missing.isEmpty && rewritten.next == nil, "its places are in a text nobody reads any more")
    }

    /// Lost mid-way, a take knows only where it started: it is in the video, with no place in it.
    @Test func aTakeLostMidWayHasNoPlace() throws {
        let lost = take(5, from: "Segunda parte", until: "Segunda parte")
        let video = try video([parts[0], parts[2], lost])
        #expect(numbers(video) == [1, 3] && video.unplaced.map(\.number) == [5])
    }

    // MARK: - Short scripts and other writing

    @Test func aShortScriptHasItsPartsToo() {
        let short = TestData.script()
        let first = ContinuationData.take(1, of: short, until: "Body line")
        #expect(next([first], in: short) == "body line call")
        #expect(next([first, ContinuationData.take(2, of: short, from: "Body line", until: nil)], in: short) == "the top")
    }

    @Test func japaneseGoesOnAtItsSentence() {
        let text = "今日は朝の習慣について話します。まず窓を開けて深呼吸をします。そして水を飲みます。\n\n次に、今日やりたいことを三つ書きます。最後に、好きな音楽を聴きます。"
        let script = TestData.script(text: text, language: .japanese)
        let words = ScriptWords(text: text, language: .japanese)
        let window = ContinuationData.place("まず窓", in: script)
        var take = ContinuationData.take(1, of: script, until: nil)
        take.reading?.end = words.place(ofWord: words.word(at: window) + 3)
        #expect(TakeParts(of: take, among: [take], script: script).next?.start == window)
    }

    /// The rule runs on opening, on coming back and when the takes change: quick on a long script with many takes.
    @Test func manyTakesOfALongScriptAreQuick() {
        let long = TestData.script(text: (1...80).map { "Sentence number \($0) says one thing and nothing more than that." }.joined(separator: " "))
        var older = long
        older.text += " One last line."
        let takes = (1...40).map { ContinuationData.take($0, of: $0.isMultiple(of: 2) ? long : older, until: "Sentence number 40") }
        let clock = ContinuousClock()
        let spent = clock.measure { _ = TakeParts(of: takes[0], among: takes.reversed(), script: long) }
        #expect(spent < .seconds(2), "in Debug, on a busy Mac")
    }
}
