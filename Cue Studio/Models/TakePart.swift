//
//  TakePart.swift
//  Cue Studio
//

import Foundation

/// The video a take belongs to, decided when its recording starts (`PrompterViewModel`): a script can have two videos (two outfits, two
/// days), and its id alone would mix their takes. Takes from before this have none and are never put together.
nonisolated struct TakePart: Codable, Hashable, Sendable {
    /// The same for every take of one video; made with its first.
    var video: UUID
    /// Which part of the video it is, from 1, when there is no script to say it. With one it is nil: where the take was read says it
    /// (`TakeReading`), and a number beside that could only contradict it.
    var number: Int?
    /// The take this one was recorded to replace (Redo this part, on the camera): it plays in that take's place even when it stops earlier,
    /// and the words it didn't reach are asked for again (`TakeParts`). Nil for any other take.
    var redoes: UUID?
}
