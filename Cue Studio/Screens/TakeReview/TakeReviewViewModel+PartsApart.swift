//
//  TakeReviewViewModel+PartsApart.swift
//  Cue Studio
//

import Foundation

extension TakeReviewViewModel {
    /// The video is recorded in parts that no edit has put together yet (`TakeStage.isPutTogether`): Share would post one piece of it.
    var arePartsApart: Bool {
        guard let take else { return false }
        return takes.parts(of: take, script: library.script(id: take.scriptID)).isInParts && !TakeStage.isPutTogether(siblings)
    }

    /// Share on a video whose parts are apart, from any way in (the review's button, Takes, the first voyage, a reminder): it says so and
    /// gives the take to open the editor on, where the parts become one video; nil when Share can go ahead.
    func partsToPutTogether() -> Take? {
        guard arePartsApart, let take else { return nil }
        toast.show(String(localized: "Put your parts together first"))
        return take
    }
}
