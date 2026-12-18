//
//  TakeStage+Parts.swift
//  Cue Studio
//

import Foundation

nonisolated extension TakeStage {
    /// A video's stage, recorded in parts or not (`TakeParts`): the one Takes, the review, Scripts and the reminders all say.
    /// - Parameter script: the video's script as it is now; nil reads the text its takes read.
    init(video takes: [Take], hasDraft: (UUID) -> Bool, script: Script? = nil) {
        self.init(takes: takes, hasDraft: hasDraft, parts: Self.playing(TakeParts(video: takes, script: script)))
    }

    /// The takes playing a video's parts, for `init(takes:hasDraft:parts:)`; nil when the video isn't in parts.
    nonisolated static func playing(_ parts: TakeParts?) -> [UUID]? {
        guard let parts, parts.isInParts else { return nil }
        return parts.parts.map(\.take.id)
    }

    /// The take whose edit holds a video in parts together (`holder(of:playing:)`); nil while its parts are apart or it isn't in parts.
    static func holder(of takes: [Take], script: Script? = nil) -> Take? {
        playing(TakeParts(video: takes, script: script)).flatMap { holder(of: takes, playing: $0) }
    }

    /// A video in parts that an edit holds together.
    static func isPutTogether(_ takes: [Take], script: Script? = nil) -> Bool {
        holder(of: takes, script: script) != nil
    }
}
