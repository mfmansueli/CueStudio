//
//  TakeParts.swift
//  Cue Studio
//

import Foundation

/// A video recorded in parts: its takes in the order of the script, one for each part, whatever the order they were recorded in. Worked out
/// from where each take was read (`TakeReading`), never from its number, its file or its script's id alone, so a deleted take, its Undo or an
/// edited script need nothing of their own. The recorder, the review, the script's page, Takes and Quick edit all ask this one rule.
///
/// Only a script's takes of one video (`TakePart.video`) are put together. Anything else is one part, the take asked about, and everything
/// stays as it is for one take: an old or an imported take, one without a script, a video of whole takes, the switch off.
nonisolated struct TakeParts: Equatable, Sendable {
    /// One part of the video, in its place.
    struct Part: Equatable, Identifiable, Sendable {
        /// The try that stands for the part: the creator's star, else the one that read it to its end, else the newest.
        let take: Take
        /// Its other tries, newest first. A take that covers two parts is a try at both.
        let tries: [Take]
        /// Why `take` stands among its tries; nil when it is the only one, or when Cue can't say it honestly.
        let reason: TryReason?
        /// How many words at its start the part before it says too (a take that stopped inside a sentence, gone on from its start).
        let repeatedWords: Int
        /// Most of what it reads was rewritten in the script since: it keeps its place, and is worth recording again.
        let isRewritten: Bool
        /// The words of the script it plays now; nil for a take alone.
        var words: Range<Int>?
        /// Which piece of `take` it is: 0, unless a stretch inside the take went unsaid (jumped over by a drag forward, `TakeReading.skipped`,
        /// or written in since), which leaves the take in pieces with a gap between them. Quick edit cuts the take at `spoken`.
        var piece = 0
        /// `words` in the text `take` read (`Take.scriptReference`'s words), for Quick edit to cut its video by the transcript's timings.
        var spoken: Range<Int>?

        var id: UUID { TakeParts.pieceID(of: take.id, piece) }
    }

    /// Words of the script that no part says.
    struct Missing: Equatable, Identifiable, Sendable {
        let start: ScriptPlace
        /// The first sentence of them, as written.
        let opening: String
        /// Where it goes: before the part at this index, or after the last one (`parts.count`).
        let position: Int
        /// The number of the take right before it; nil at the script's top.
        let takeBefore: Int?
        /// Takes that do say them, though they don't play. Empty: not recorded yet.
        let heldBy: [Take]

        var id: ScriptPlace { start }
    }

    /// The video (`TakePart.video`); nil for a take that is a video alone.
    let video: UUID?
    /// In the script's order, never empty.
    let parts: [Part]
    let missing: [Missing]
    /// What to record next: the first missing words after the newest take, else the first ones. Nil when nothing is left.
    let next: Missing?
    /// `next` is a gap the creator left earlier, not where the newest take stopped.
    let nextFillsAGap: Bool
    /// Takes of the video with no place in the script as it is now: their words were rewritten, or where they stopped isn't known.
    let unplaced: [Take]
    /// For each take in pieces, how many words it read: all its pieces, played or not, and a middle a later take redid (decision F), not
    /// a stretch it jumped over. Its length is shared by them (`seconds`).
    private var pieceWords: [UUID: Int] = [:]

    /// Two takes or more play: the video has to be put together. A video of whole takes never is.
    var isInParts: Bool { parts.count > 1 }

    /// - Parameters:
    ///   - take: any take of the video.
    ///   - takes: where its other takes are looked for; any order.
    ///   - script: its script as it is now; nil (deleted) reads the text the newest take read.
    ///   - isOn: the switch; off, every take is alone.
    init(of take: Take, among takes: [Take], script: Script?, isOn: Bool = TakeContinuation.isEnabled) {
        guard isOn, let video = take.part?.video, take.scriptID != nil else {
            self.init(alone: take, video: nil)
            return
        }
        let key = take.videoKey
        let row = takes.filter { $0.videoKey == key }.sorted { $0.recordedAt > $1.recordedAt }
        let own = row.filter { $0.part?.video == video && $0.reading != nil }
        guard let newest = own.first, let script = script ?? newest.scriptReference else {
            self.init(alone: take, video: video)
            return
        }
        var places = ScriptTakePlaces(script: script)
        var placed = own.compactMap { places.place($0) }
        // Nothing of what was read is left in the script: the order is still the one of the text they read, which nobody goes on reading.
        var isStillWritten = true
        if placed.isEmpty, let readText = newest.scriptReference, readText.text != script.text {
            places = ScriptTakePlaces(script: readText)
            placed = own.compactMap { places.place($0) }
            isStillWritten = false
        }
        let read = placed
        placed = Self.redoneMiddles(in: placed, places: &places)
        // Words written into a recorded part are missing too (M9): never what takes a whole take apart.
        let redone = Self.redone(among: placed)
        var withAdded = false
        var pieces = Self.pieces(of: placed, withAdded: withAdded, redone: redone)
        var playing = TakeOrder.playing(pieces.map(\.span))
        let isWhole = playing.count == 1 && playing.allSatisfy {
            $0.start <= ScriptSentences.imprecision && places.now.reachesTheEnd($0.end, heard: true)
        }
        if !isWhole, placed.contains(where: { !$0.added.isEmpty }) {
            withAdded = true
            pieces = Self.pieces(of: placed, withAdded: withAdded, redone: redone)
            playing = TakeOrder.playing(pieces.map(\.span))
        }
        let isInParts = playing.count > 1
        // A video of whole takes goes on with its best one, as it always did, and one that has the whole script already has nothing missing.
        // Only one recorded after the newest take that knows what it read: a part recorded since goes on from it (M11).
        let hasItAll = !isInParts && row.contains { places.isOldWholeTake($0) && $0.recordedAt > newest.recordedAt }
        let missing = isStillWritten && !hasItAll ? Self.missing(between: playing, pieces: pieces, in: places.now) : []
        let open = missing.filter(\.heldBy.isEmpty)
        let end = places.end(of: newest)?.next ?? 0
        let after = open.first { places.now.words.word(at: $0.start) >= end - ScriptSentences.imprecision }
        let next = after ?? open.first
        guard isInParts else {
            self.init(alone: take, video: video, missing: missing, next: next, nextFillsAGap: after == nil && next != nil)
            return
        }
        let known = Set(placed.map(\.take.id))
        self.init(
            video: video, parts: Self.parts(playing, pieces: pieces), missing: missing, next: next,
            nextFillsAGap: after == nil && next != nil, unplaced: own.filter { !known.contains($0.id) }
        )
        // A take redone only in its middle read that stretch too: its length is shared by everything it read, not only what plays.
        let wholes = Dictionary(read.map { ($0.take.id, $0.pieces(withAdded: withAdded)) }) { first, _ in first }
        pieceWords = Dictionary(grouping: pieces, by: \.take.id).mapValues { group in
            (wholes[group[0].take.id] ?? group.map(\.words)).reduce(0) { $0 + $1.count }
        }
    }

    /// The parts of one video's takes (`TakeVideoKey`), asked only of one that can have them: two takes or more that know their video and
    /// what they read. Nil for any other.
    init?(video takes: [Take], script: Script?) {
        let known = takes.filter { $0.part != nil && $0.reading != nil }
        guard known.count > 1, let newest = known.max(by: { $0.recordedAt < $1.recordedAt }) else { return nil }
        self.init(of: newest, among: takes, script: script)
    }

    /// A video of one part so far (QA 18/12/2026: the camera said "Part 1 is in." while Takes said Ready to post): every take of it knows
    /// its video and what it read (no take from before, no import), the newest read words of the script, and words no take says are still
    /// to record. Takes, the Scripts row and the reminders show it as a video in parts ("1 part · 2 to record"); `isInParts` stays two
    /// parts or more for everything else. Nil for any other video.
    static func lonePart(video takes: [Take], script: Script?, isOn: Bool = TakeContinuation.isEnabled) -> TakeParts? {
        guard isOn, let newest = takes.max(by: { $0.recordedAt < $1.recordedAt }),
              takes.allSatisfy({ $0.part != nil && $0.reading != nil && $0.scriptID != nil }),
              let text = script ?? newest.scriptReference else { return nil }
        // A take that read nothing (Voice in a silent room) has no place: it is no part.
        var places = ScriptTakePlaces(script: text)
        guard places.place(newest) != nil else { return nil }
        let parts = TakeParts(of: newest, among: takes, script: script, isOn: isOn)
        guard !parts.isInParts, parts.video != nil, parts.missing.contains(where: \.heldBy.isEmpty) else { return nil }
        return parts
    }

    /// How long each part plays: its take's length, shared by the words it read among the pieces of a take that skipped a stretch or
    /// whose middle a later take redid.
    var seconds: [TimeInterval] {
        parts.map { part in
            guard let count = part.words?.count, let total = pieceWords[part.take.id], total > 0, total != count else {
                return part.take.duration
            }
            return part.take.duration * Double(count) / Double(total)
        }
    }

    /// The part `take` plays or is a try of; nil when it is none (the video isn't in parts, or the take has no place in it).
    func part(holding take: Take) -> Part? {
        guard isInParts else { return nil }
        return parts.first { $0.take.id == take.id || $0.tries.contains { $0.id == take.id } }
    }

    /// Where `take` started, for its Retake; nil is the top (a take from before takes noted it, or whose place is gone).
    static func start(of take: Take, in script: Script) -> ScriptPlace? {
        var places = ScriptTakePlaces(script: script)
        guard let start = places.start(of: take), start > 0, start < places.now.count else { return nil }
        return places.now.words.place(ofWord: start)
    }

    // MARK: - Putting it together

    private init(video: UUID?, parts: [Part], missing: [Missing], next: Missing?, nextFillsAGap: Bool, unplaced: [Take]) {
        self.video = video
        self.parts = parts
        self.missing = missing
        self.next = next
        self.nextFillsAGap = nextFillsAGap
        self.unplaced = unplaced
    }

    private init(alone take: Take, video: UUID?, missing: [Missing] = [], next: Missing? = nil, nextFillsAGap: Bool = false) {
        let part = Part(take: take, tries: [], reason: nil, repeatedWords: 0, isRewritten: false)
        self.init(video: video, parts: [part], missing: missing, next: next, nextFillsAGap: nextFillsAGap, unplaced: [])
    }

    /// A stretch of a placed take that can play: all of it, or a piece between stretches it skipped.
    private struct Piece {
        let placed: ScriptTakePlaces.Placed
        let index: Int
        let words: Range<Int>
        /// A later take of the video was recorded to redo this one (`TakePart.redoes`).
        let isRedone: Bool

        var take: Take { placed.take }

        /// The word it really got to: the take's, for its last piece.
        var stopped: Int { words.upperBound == placed.end ? placed.stopped : words.upperBound }

        var span: TakeOrder.Span {
            let star: TakeOrder.Star? = take.isBest ? take.bestMarkedAt.map { .since($0) } ?? .always : nil
            return TakeOrder.Span(
                id: TakeParts.pieceID(of: take.id, index), start: words.lowerBound, end: words.upperBound, recordedAt: take.recordedAt, star: star,
                isRedone: isRedone
            )
        }
    }

    /// A take recorded again only in its middle (a whole take, then one passage of it, decision F): the newer one plays there, the older
    /// one around it, in two pieces. Not for a try that starts or stops where the older one does (a try of the part), a few words (a false
    /// start), or an older take starred after it (the creator chose it whole).
    private static func redoneMiddles(in placed: [ScriptTakePlaces.Placed], places: inout ScriptTakePlaces) -> [ScriptTakePlaces.Placed] {
        let margin = ScriptSentences.imprecision
        var result: [ScriptTakePlaces.Placed] = []
        for outer in placed {
            let inside = placed.filter { inner in
                let starredSince = outer.take.isBest && (outer.take.bestMarkedAt.map { $0 > inner.take.recordedAt } ?? true)
                return inner.take.recordedAt > outer.take.recordedAt && !starredSince && !inner.isRewritten && inner.take.reading?.isForEdit != true
                    && inner.start > outer.start + margin && inner.end < outer.end - margin && inner.end - inner.start > margin
            }
            result.append(inside.reduce(outer) { places.skipping($1.start..<$1.end, in: $0) })
        }
        return result
    }

    private static func pieces(of placed: [ScriptTakePlaces.Placed], withAdded: Bool, redone: Set<UUID>) -> [Piece] {
        placed.flatMap { here in
            here.pieces(withAdded: withAdded).enumerated().map {
                Piece(placed: here, index: $0.offset, words: $0.element, isRedone: redone.contains(here.take.id))
            }
        }
    }

    /// The takes a later take redoes (Redo this part), when that one was read over the same words: one read somewhere else redoes nothing.
    private static func redone(among placed: [ScriptTakePlaces.Placed]) -> Set<UUID> {
        let byID = Dictionary(placed.map { ($0.take.id, $0) }) { first, _ in first }
        return Set(placed.compactMap { redo in
            guard let id = redo.take.part?.redoes, let tried = byID[id], tried.take.recordedAt < redo.take.recordedAt,
                  min(redo.end, tried.end) > max(redo.start, tried.start) else { return nil }
            return id
        })
    }

    /// A piece's own id: the take's for its first piece (a take in one piece is the part), one made from it for the others.
    static func pieceID(of take: UUID, _ piece: Int) -> UUID {
        guard piece > 0 else { return take }
        var bytes = take.uuid
        bytes.15 ^= UInt8(truncatingIfNeeded: piece)
        bytes.14 ^= 0xA5
        return UUID(uuid: bytes)
    }

    private static func parts(_ playing: [TakeOrder.Span], pieces: [Piece]) -> [Part] {
        let byID = Dictionary(pieces.map { ($0.span.id, $0) }) { first, _ in first }
        return playing.enumerated().compactMap { index, span in
            guard let here = byID[span.id] else { return nil }
            let before = index > 0 ? byID[playing[index - 1].id]?.stopped : nil
            return part(here, span: span, repeated: max(0, (before ?? 0) - span.start), playing: playing, pieces: pieces)
        }
    }

    private static func part(_ here: Piece, span: TakeOrder.Span, repeated: Int, playing: [TakeOrder.Span], pieces: [Piece]) -> Part {
        let playingIDs = Set(playing.map(\.id))
        let spans = pieces.map(\.span)
        var seen: Set<UUID> = [here.take.id]
        let tries = zip(spans, pieces).filter { other, piece in
            let shared = other.overlap(with: span)
            return !playingIDs.contains(other.id) && shared > 0 && playing.allSatisfy { $0.overlap(with: other) <= shared }
                && seen.insert(piece.take.id).inserted
        }
        let reason: TryReason? = if tries.isEmpty {
            nil
        } else if TakeOrder.countsItsStar(span, among: spans) {
            .picked
        } else if tries.allSatisfy({ $0.0.recordedAt < span.recordedAt }) {
            .newest
        } else if here.take.reading?.followedVoice == true, tries.allSatisfy({ $0.0.recordedAt < span.recordedAt || $0.0.end < span.end }) {
            .readToTheEnd
        } else {
            // A text that only scrolled says nothing of what was said.
            nil
        }
        return Part(
            take: here.take, tries: tries.map(\.1.take).sorted { $0.recordedAt > $1.recordedAt }, reason: reason, repeatedWords: repeated,
            isRewritten: here.placed.isRewritten, words: here.words, piece: here.index, spoken: here.placed.read(here.words)
        )
    }

    /// The stretches no playing take covers: before, between and after them. A word or two is how a take starts, not a gap
    /// (`ScriptSentences.imprecision`), and the script's end allows for its closing words.
    private static func missing(between playing: [TakeOrder.Span], pieces: [Piece], in script: ScriptSentences) -> [Missing] {
        guard !playing.isEmpty else { return [] }
        let numbers = Dictionary(pieces.map { ($0.span.id, $0.take.number) }) { first, _ in first }
        var found: [Missing] = []
        var word = 0
        for position in 0...playing.count {
            let until = position < playing.count ? playing[position].start : script.count
            let isGap = position < playing.count ? until - word > ScriptSentences.imprecision : !script.reachesTheEnd(word, heard: true)
            if isGap {
                // A take whose pieces only go around the stretch (it jumped over it) doesn't say it, nor one redone since.
                let held = pieces.filter {
                    !$0.isRedone && min($0.words.upperBound, until) - max($0.words.lowerBound, word) > ScriptSentences.imprecision
                }.map(\.take)
                let place = script.words.place(ofWord: word)
                let before = position > 0 ? numbers[playing[position - 1].id] : nil
                found.append(Missing(
                    start: place, opening: script.opening(at: place), position: position, takeBefore: before, heldBy: held
                ))
            }
            if position < playing.count { word = max(word, playing[position].end) }
        }
        return found
    }
}
