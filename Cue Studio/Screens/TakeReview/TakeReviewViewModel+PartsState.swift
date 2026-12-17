//
//  TakeReviewViewModel+PartsState.swift
//  Cue Studio
//

import Foundation

extension TakeReviewViewModel {
    /// The video this take is a part of, as the review shows it (`ReviewPartsState`); nil without a take.
    var partsState: ReviewPartsState? {
        guard let take else { return nil }
        let parts = takes.parts(of: take, script: library.script(id: take.scriptID))
        let holder = siblings.first { $0.edit != nil }
        return ReviewPartsState(
            take: take, parts: parts, isPutTogether: TakeStage.isPutTogether(siblings), editedDuration: holder?.edit?.editedDuration ?? holder?.duration
        )
    }

    /// The video is recorded in parts that no edit has put together yet (`TakeStage.isPutTogether`): Share would post one piece of it.
    var arePartsApart: Bool { partsState?.stage == .apart }

    /// The bar's title: "TAKE 2 OF 3", or "TAKE 1" for a video of one take. A video in parts too: a part's number changes as parts are
    /// recorded out of order, a take's never does (decision B, 17/12/2026).
    func placeLabel(for take: Take) -> String {
        guard siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == take.id }) else { return String(localized: "TAKE \(take.number)") }
        return String(localized: "TAKE \(index + 1) OF \(siblings.count)")
    }

    /// Share on a video whose parts are apart, from any way in (the review's button, Takes, the first voyage, a reminder): it says so and
    /// gives the take to open the editor on, where the parts become one video; nil when Share can go ahead.
    func partsToPutTogether() -> Take? {
        guard arePartsApart, let take else { return nil }
        toast.show(String(localized: "Put your parts together first"))
        return take
    }
}
