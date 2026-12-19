//
//  JoinRepeat.swift
//  Cue Studio
//

import Foundation

/// A part that stopped inside a sentence, and the part after it that says that sentence again from its start (the recorder goes back to
/// a sentence's start, so a join joins one voice, not two halves): the first part's half sentence is said twice once they play one after
/// the other. Its recording is cut where the sentence the next part starts with begins, at the words heard in it (`PartPieceTimes`), so
/// the sentence plays once, whole. The same for two parts that overlap by whole sentences. Pure.
nonisolated enum JoinRepeat {
    /// The words of the text `take` read (`Take.scriptReference`) that play before `next`: from where `take` started to where `next`
    /// starts. Nil when `next` says nothing again that `take` said, or starts where `take` did (a try of the same passage, not a part after it).
    /// - Parameter script: as it is now; nil reads the text `next` read.
    static func kept(by take: Take, before next: Take, script: Script?) -> Range<Int>? {
        guard let script = script ?? next.scriptReference ?? take.scriptReference else { return nil }
        var places = ScriptTakePlaces(script: script)
        guard let placed = places.place(take), let start = places.start(of: next), start > placed.start, start < placed.stopped else {
            return nil
        }
        return places.read(placed.start..<start, of: take)
    }
}
