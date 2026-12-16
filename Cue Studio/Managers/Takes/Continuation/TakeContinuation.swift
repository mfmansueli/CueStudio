//
//  TakeContinuation.swift
//  Cue Studio
//

import Foundation

/// Where the next take of a script starts (Smart Take Continuation, the owner's request of 16/12/2026): a creator who records a script in
/// parts finds the text where the last saved take stopped. Worked out from the takes there are, so a deleted take, its Undo, another network
/// or an edited script need nothing of their own. In order:
/// 1. No take with a known place: the top.
/// 2. Only the **sequence** counts: the takes since the last one that started the script over (`TakeReading.startsOver`).
/// 3. Only runs from the top in it, and a take of the video, old or new, with the whole script: the top. They are picking the best of several.
/// 4. Else where the newest take stopped, moved to its sentence's start, past what the sequence's other takes already have.
/// 5. At the script's end: the first part nobody recorded, or else the top.
/// 6. A take whose place can't be found in the edited script isn't counted.
nonisolated struct TakeContinuation: Sendable {
    // MARK: - Switches

    /// Off, every take starts at the top, as it always did (takes still note what they read, for the day it is back on).
    /// `-uiTestNoTakeContinuation` turns it off in Debug.
    static var isEnabled: Bool {
        #if DEBUG
        !CommandLine.arguments.contains("-uiTestNoTakeContinuation")
        #else
        true
        #endif
    }

    /// The owner's three choices, each in this one place.
    ///
    /// Back (‹) from a take's review goes on from where the takes stopped; false: it goes to the top, and only the script page goes on.
    static let backContinues = true
    /// A take that stopped inside a sentence goes on from that sentence's start; false: from the very word it stopped at.
    static let goesBackToTheSentence = true
    /// "Pick your best take" opens by itself only while the takes are whole runs to choose from; false: after every second take, parts too.
    static let pickWaitsForWholeTakes = true

    // MARK: - Answers

    /// A place to go on from, and the take it comes after.
    struct Point: Equatable, Sendable {
        let place: ScriptPlace
        let takeNumber: Int
    }

    /// Where the next take starts; nil is the top.
    let next: Point?
    /// The sequence has a take that started inside the script: its takes are parts of one video, not versions of it.
    let isInParts: Bool

    /// - Parameters:
    ///   - takes: one video's takes (`TakeVideoKey`), newest first, as the library gives them.
    ///   - script: the script as it is now.
    init(takes: [Take], script: Script) {
        let sequence = Self.sequence(of: takes)
        var texts = Texts(script: script)
        guard !sequence.isEmpty, texts.now.count > 0 else {
            next = nil
            isInParts = false
            return
        }
        let parts = sequence.compactMap { texts.part($0) }
        isInParts = parts.contains { !$0.isFromTheTop }
        let isVersions = !isInParts && takes.contains { texts.isWhole($0) }
        next = isVersions ? nil : Self.next(after: parts, in: texts.now)
    }

    /// Where `take` started, for its Retake; nil is the top (a take from before takes noted it, or whose place is gone).
    static func start(of take: Take, in script: Script) -> ScriptPlace? {
        var texts = Texts(script: script)
        guard let start = texts.part(take)?.start, start > 0, start < texts.now.count else { return nil }
        return texts.now.words.place(ofWord: start)
    }

    // MARK: - The rule

    /// What a take covers of the script as it is now, in words.
    private struct Part {
        let number: Int
        /// Nil when where it started is gone from the script: it still says where it stopped.
        let start: Int?
        let end: Int
        let isFromTheTop: Bool
    }

    /// The takes since the last one that started over, it included, newest first.
    private static func sequence(of takes: [Take]) -> [Take] {
        let noted = takes.filter { $0.reading != nil }
        guard let first = noted.firstIndex(where: { $0.reading?.startsOver == true }) else { return noted }
        return Array(noted[...first])
    }

    private static func next(after parts: [Part], in script: ScriptSentences) -> Point? {
        guard let newest = parts.first else { return nil }
        var place = past(parts, from: newest.end, after: newest.number)
        if script.reachesTheEnd(place.word, heard: true) { place = past(parts, from: 0, after: newest.number) }
        guard place.word > 0, !script.reachesTheEnd(place.word, heard: true) else { return nil }
        return Point(place: script.words.place(ofWord: place.word), takeNumber: place.number)
    }

    /// The first word from `word` on that no part covers, and the take right before it. A part that starts a word or two later than the one
    /// before it ended leaves no gap (`ScriptSentences.imprecision`).
    private static func past(_ parts: [Part], from word: Int, after number: Int) -> (word: Int, number: Int) {
        var place = (word: word, number: number)
        while let part = parts.first(where: { ($0.start ?? $0.end) <= place.word + ScriptSentences.imprecision && $0.end > place.word }) {
            place = (part.end, part.number)
        }
        return place
    }

    /// The script now and the texts the takes read, each cut into words once.
    private struct Texts {
        let script: Script
        let now: ScriptSentences
        private var read: [String: (sentences: ScriptSentences, finder: ScriptPlaceFinder)] = [:]

        init(script: Script) {
            self.script = script
            now = ScriptSentences(text: script.text, language: script.language)
        }

        mutating func text(of take: Take) -> (sentences: ScriptSentences, finder: ScriptPlaceFinder)? {
            guard let text = take.captionScript(current: script)?.text else { return nil }
            if let known = read[text] { return known }
            let sentences = text == script.text ? now : ScriptSentences(text: text, language: script.language)
            let entry = (sentences, ScriptPlaceFinder(read: sentences.words, now: now.words))
            read[text] = entry
            return entry
        }

        mutating func part(_ take: Take) -> Part? {
            guard let reading = take.reading, let (sentences, finder) = text(of: take) else { return nil }
            let start = sentences.start(near: sentences.words.word(at: reading.start))
            // A text that never moved stopped where it started, whatever its sentence.
            let end = reading.end == reading.start
                ? start : sentences.next(afterStoppingAt: sentences.words.word(at: reading.end), heard: reading.followedVoice)
            guard let place = finder.end(before: end) else { return nil }
            return Part(number: take.number, start: finder.start(at: start), end: place, isFromTheTop: start == 0)
        }

        /// The take has the whole script it read, from its start to its end. A take from before takes noted it: one about as long as the
        /// script reads (two thirds, for a fast reader).
        mutating func isWhole(_ take: Take) -> Bool {
            guard let (sentences, _) = text(of: take), sentences.count > 0 else { return false }
            guard let reading = take.reading else {
                let recorded = take.edit?.sourceDuration ?? take.duration
                let text = take.captionScript(current: script)?.text ?? ""
                return recorded >= ReadTime.seconds(for: text, language: script.language) * 2 / 3
            }
            return sentences.start(near: sentences.words.word(at: reading.start)) == 0
                && sentences.reachesTheEnd(sentences.words.word(at: reading.end), heard: reading.followedVoice)
        }
    }
}
