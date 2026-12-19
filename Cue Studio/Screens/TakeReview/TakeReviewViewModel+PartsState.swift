//
//  TakeReviewViewModel+PartsState.swift
//  Cue Studio
//

import Foundation

extension TakeReviewViewModel {
    /// The video this take is a part of, as the review shows it (`ReviewPartsState`); nil without a take.
    var partsState: ReviewPartsState? {
        #if DEBUG
        StackDepthProbe.note()
        #endif
        guard let take else { return nil }
        let parts = takes.parts(of: take, script: library.script(id: take.scriptID))
        let holder = TakeStage.holder(of: siblings, playing: parts.parts.map(\.take.id))
        return ReviewPartsState(
            take: take, parts: parts, isPutTogether: holder != nil, editedDuration: holder?.edit?.editedDuration ?? holder?.duration
        )
    }

    /// The video is recorded in parts that no edit has put together yet (`TakeStage.holder`): Share would post one piece of it.
    var arePartsApart: Bool { partsState?.stage == .apart }

    /// The bar's title: "TAKE 2 OF 3", or "TAKE 1" for a video of one take. A video in parts too: a part's number changes as parts are
    /// recorded out of order, a take's never does (decision B, 17/12/2026).
    func placeLabel(for take: Take) -> String {
        guard siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == take.id }) else { return String(localized: "TAKE \(take.number)") }
        return String(localized: "TAKE \(index + 1) OF \(siblings.count)")
    }

    /// The take whose file and edit leave Cue from this review: the take itself, or, once its video's parts are put together, the take holding
    /// the edit that makes them one video (Share or Save on any part sends the video, never that part alone).
    var videoTake: Take? {
        guard let take, partsState?.stage == .together else { return take }
        return TakeStage.holder(of: siblings, script: library.script(id: take.scriptID)) ?? take
    }

    /// Every way a part apart could leave Cue (Save, Share, a queue, Ready to travel, the share sheet) stops here: it says so and asks the view
    /// to open the editor on the take (`partsEditRequest`), where the parts become one video. False when the export can go ahead.
    func refusesAPart() -> Bool {
        guard let take = partsToPutTogether() else { return false }
        partsEditRequest = take
        return true
    }

    /// Share on a video whose parts are apart, from any way in (the review's button, Takes, the first voyage, a reminder): it says so and
    /// gives the take to open the editor on, where the parts become one video; nil when Share can go ahead.
    func partsToPutTogether() -> Take? {
        guard arePartsApart, let take else { return nil }
        toast.show(String(localized: "Put your parts together first"))
        return take
    }

    /// "Suggest best" sits after a script's takes once there are two or more; never in a video in parts, whose takes are pieces of it.
    var offersBestSuggestion: Bool { take?.isFreestyle == false && siblings.count > 1 && partsState.map { ![.apart, .together].contains($0.stage) } != false }
}
