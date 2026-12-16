//
//  IdeaPromptDraft.swift
//  Cue Studio
//

import Foundation

/// What the creator has put in the idea card of the empty Scripts screen: the text, shared by the
/// card, the composer sheet and the generation flow (`IdeaDraftService` holds the one copy). The
/// rules are here, apart from the views: nothing can be sent while the field holds only spaces or a
/// dictation is still writing, and a dictation only ever writes its own segment of the text.
nonisolated struct IdeaPromptDraft: Equatable, Sendable {
    /// The most characters an idea can have: about 330 words, room for the whole story behind a video (a creator, 16/12/2026: 200 stopped
    /// them halfway through their idea). The field shows five lines and scrolls; the same limit whoever writes, so changing the writer never
    /// cuts an idea. Ultra AI takes far more; on the iPhone's own model (4096 tokens) it leaves the script its room.
    static let maxCharacters = 2000
    /// From here the field says how many characters are left to use.
    static let counterStart = 1800
    /// The part of a long idea that names the video: what Cue itself reads for a length, a format or "five things", where a whole story would
    /// mislead it ("it took me three minutes"). An idea up to this long is read whole.
    static let subjectCharacters = 200

    var text = ""
    /// Set from the moment dictation starts until the last word has been written; nil otherwise.
    private(set) var dictation: DictationSegment?

    /// The field is full: nothing more can be typed, pasted or dictated into it.
    var isAtLimit: Bool { text.count >= Self.maxCharacters }

    /// The field is close enough to its limit to show the count.
    var showsCounter: Bool { text.count >= Self.counterStart }

    /// `new`, the text the field wants to become after an edit of `old`, kept within the limit. What was inserted is what gives way:
    /// typing at the limit does nothing, a paste that doesn't fit goes in as far as it does, and the text on both sides of it stays
    /// (the end of the idea is never what is cut).
    static func limited(_ new: String, replacing old: String) -> String {
        let overshoot = new.count - maxCharacters
        guard overshoot > 0 else { return new }
        let newer = Array(new)
        let older = Array(old)
        let shared = min(newer.count, older.count)
        var head = 0
        while head < shared, newer[head] == older[head] { head += 1 }
        var tail = 0
        while tail < shared - head, newer[newer.count - 1 - tail] == older[older.count - 1 - tail] { tail += 1 }
        let inserted = newer[head..<(newer.count - tail)]
        let kept = Array(newer[..<head]) + inserted.prefix(max(0, inserted.count - overshoot)) + Array(newer[(newer.count - tail)...])
        return String(kept.prefix(maxCharacters))
    }

    /// What `idea` is about, in its own first words: all of a short one; of a longer one its opening sentences within `subjectCharacters`,
    /// or as many whole words of the first.
    static func subject(of idea: String) -> String {
        let text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > subjectCharacters else { return text }
        let opening = text.prefix(subjectCharacters)
        if let end = opening.lastIndex(where: { ".!?…。！？؟।\n".contains($0) }), opening.distance(from: opening.startIndex, to: end) >= 20 {
            return String(opening[...end]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let space = opening.lastIndex(where: \.isWhitespace) else { return String(opening) }
        return String(opening[..<space]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The text without the spaces around it: what is sent, and what decides whether anything can be.
    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The arrow is on when there is something to send and Apple Intelligence can write it. Never
    /// while a dictation is still writing: what is sent is what was reviewed.
    func canSubmit(isAvailable: Bool, isDictating: Bool = false) -> Bool {
        isAvailable && !isDictating && !trimmedText.isEmpty
    }

    /// What goes to the generation flow; nil while there is nothing to send.
    var submission: String? {
        trimmedText.isEmpty ? nil : trimmedText
    }

    // MARK: - Dictation

    /// Starts a dictation at `caret` (a character offset; nil is the end). Nothing is written yet.
    mutating func beginDictation(caret: Int?) {
        dictation = DictationSegment(in: text, caret: caret)
    }

    /// The transcript so far. Replaces only what the dictation wrote before; ignored when no
    /// dictation is running (a late result after the creator took over).
    mutating func hear(_ transcript: String) {
        guard var segment = dictation else { return }
        segment.hear(transcript, limit: Self.maxCharacters)
        text = segment.text
        dictation = segment
    }

    /// Done writing: the words stay and the dictation lets go of them. Returns where they end.
    @discardableResult
    mutating func endDictation() -> Int? {
        defer { dictation = nil }
        guard let segment = dictation, segment.hasWords else { return nil }
        return segment.endOffset
    }

    /// The field changed under the dictation (typing, paste, autofill, Writing Tools): the
    /// dictation stops writing, so it can never overwrite what the creator just did.
    mutating func textChanged() {
        if let dictation, dictation.text != text { self.dictation = nil }
    }
}
