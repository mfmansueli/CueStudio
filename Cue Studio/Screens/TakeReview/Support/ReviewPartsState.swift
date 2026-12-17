//
//  ReviewPartsState.swift
//  Cue Studio
//

import Foundation

/// What a take's review shows of the video it is a part of (`TakeParts`): which of the four states it is in, where this take stands among the
/// parts and their tries, and what is still to record. Pure, so each state is tested without a screen.
///
/// - **whole**: a take of the whole script, or one without a script: the review as it always was.
/// - **moreToRead**: one take, and the script has more to read: Next part takes the Script tile's place.
/// - **apart**: two or more parts no edit has put together: the yellow button is Edit video · N parts; Save and Share wait.
/// - **together**: an edit holds the parts: the review as always, acting on the whole video.
nonisolated struct ReviewPartsState: Equatable, Sendable {
    enum Stage: Equatable, Sendable {
        case whole, moreToRead, apart, together
    }

    /// Where this take stands: its part, and which try of that part it is (in the order they were recorded).
    struct Place: Equatable, Sendable {
        let part: Int
        let attempt: Int
        let attempts: Int
    }

    let stage: Stage
    /// The video's parts, in the script's order.
    let partCount: Int
    /// Stretches of the script no take says yet (words a try that doesn't play says are not to record: Before you edit offers that try).
    let toRecord: Int
    /// Nil outside a video in parts, and for a take that isn't a try of any part.
    let place: Place?
    /// This take is the one its part plays (`TakeParts.Part.take`); nil outside a video in parts.
    let isInVideo: Bool?
    /// How long the video lasts: its edit's length once put together, else its parts' one after the other.
    let duration: TimeInterval

    /// - Parameter editedDuration: the length of the edit that put the parts together, when one did.
    init(take: Take, parts: TakeParts, isPutTogether: Bool, editedDuration: TimeInterval? = nil) {
        partCount = parts.parts.count
        toRecord = parts.missing.filter(\.heldBy.isEmpty).count
        duration = isPutTogether ? editedDuration ?? parts.parts.reduce(0) { $0 + $1.take.duration } : parts.parts.reduce(0) { $0 + $1.take.duration }
        guard parts.isInParts else {
            stage = parts.video != nil && parts.next != nil ? .moreToRead : .whole
            place = nil
            isInVideo = nil
            return
        }
        stage = isPutTogether ? .together : .apart
        isInVideo = parts.parts.contains { $0.take.id == take.id }
        guard let index = parts.parts.firstIndex(where: { $0.take.id == take.id || $0.tries.contains { $0.id == take.id } }) else {
            place = nil
            return
        }
        let tries = ([parts.parts[index].take] + parts.parts[index].tries).sorted { $0.recordedAt < $1.recordedAt }
        place = Place(part: index + 1, attempt: (tries.firstIndex { $0.id == take.id } ?? 0) + 1, attempts: tries.count)
    }

}
