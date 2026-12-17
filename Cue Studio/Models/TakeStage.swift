//
//  TakeStage.swift
//  Cue Studio
//

import Foundation

/// Where a video (the takes of one script) is on its way out: pick the best take, edit, ready to
/// post, shared. **Never set by hand**: it is read from what the creator did, so it can't drift.
nonisolated enum TakeStage: Int, CaseIterable, Identifiable, Comparable, Sendable {
    case pick, edit, ready, shared

    var id: Int { rawValue }

    static func < (lhs: TakeStage, rhs: TakeStage) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The newest take when it was recorded after the star was given (the video was filmed again): it is to pick again. Starring any take
    /// afterwards, the old one too, settles it. A star from before its time was kept never reopens the pick.
    static func takeAfterStar(in takes: [Take]) -> Take? {
        guard let star = takes.first(where: \.isBest), let markedAt = star.bestMarkedAt,
              let newest = takes.max(by: { $0.recordedAt < $1.recordedAt }),
              newest.id != star.id, newest.recordedAt > markedAt else { return nil }
        return newest
    }

    /// The first rule that matches wins: more than one take and none starred, or one recorded after the star, is **pick**; an edit
    /// still open (a Quick edit draft on any of the takes) is **edit**; nothing exported yet is
    /// **ready**; otherwise **shared**. A video recorded in parts (`TakeParts.isInParts`) is never to pick: its takes aren't versions of one
    /// another. Until an edit puts them together it is **edit**, and so is a draft open on it.
    /// - Parameter parts: a video in parts, the takes playing its parts (`TakeParts`); nil for a video of whole takes.
    init(takes: [Take], hasDraft: (UUID) -> Bool, parts: [UUID]? = nil) {
        if let parts {
            self = takes.contains(where: { hasDraft($0.id) }) || Self.holder(of: takes, playing: parts) == nil ? .edit
                : takes.contains(where: \.isExported) ? .shared : .ready
        } else if takes.count > 1 && (!takes.contains(where: \.isBest) || Self.takeAfterStar(in: takes) != nil) {
            self = .pick
        } else if takes.contains(where: { hasDraft($0.id) }) {
            self = .edit
        } else if !takes.contains(where: \.isExported) {
            self = .ready
        } else {
            self = .shared
        }
    }

    /// The take whose edit puts a video in parts together: an edit Quick edit assembled from the parts (`TakeEdit.partsSeen`, saved by Done)
    /// that has offered every take playing a part now. A part trimmed or captioned alone isn't one, and a part recorded after Done takes the
    /// video apart again until the editor offers it. Nil while the parts are apart: each is a file of its own, and sharing one would post a
    /// piece of the video.
    static func holder(of takes: [Take], playing parts: [UUID]) -> Take? {
        takes.first { take in
            guard take.isEdited, let seen = take.edit?.partsSeen else { return false }
            return Set(parts).isSubset(of: Set(seen + [take.id]))
        }
    }

    /// The pipeline header: "TO PICK", "IN EDIT", "READY", "SHARED".
    var pipelineLabel: String {
        switch self {
        case .pick: String(localized: "To pick")
        case .edit: String(localized: "In edit")
        case .ready: String(localized: "Ready")
        case .shared: String(localized: "Shared")
        }
    }

    /// The pill on a video's poster: "PICK BEST", "IN EDIT", "READY", "SHARED".
    var badgeLabel: String {
        switch self {
        case .pick: String(localized: "Pick best")
        case .edit: String(localized: "In edit")
        case .ready: String(localized: "Ready")
        case .shared: String(localized: "Shared")
        }
    }

    /// The step bar in the take review: "PICK", "EDIT", "READY", "SHARED".
    var stepLabel: String {
        switch self {
        case .pick: String(localized: "Pick")
        case .edit: String(localized: "Edit")
        case .ready: String(localized: "Ready")
        case .shared: String(localized: "Shared")
        }
    }

    /// What VoiceOver reads for the stage.
    var sentence: String {
        switch self {
        case .pick: String(localized: "Pick your best take")
        case .edit: String(localized: "In edit")
        case .ready: String(localized: "Ready to post")
        case .shared: String(localized: "Shared")
        }
    }

    /// What the "NEXT" line asks for when a video waits in this stage; nil when nothing waits
    /// (shared videos are done).
    var nextVerb: String? {
        switch self {
        case .pick: String(localized: "Pick the best take")
        case .edit: String(localized: "Finish the edit")
        case .ready: String(localized: "Post it")
        case .shared: nil
        }
    }

    /// The title and the line under it when a stage has no video (a stage picked in the pipeline).
    var emptyTitle: String {
        switch self {
        case .pick, .edit: String(localized: "All caught up")
        case .ready: String(localized: "Nothing ready yet")
        case .shared: String(localized: "Nothing here yet")
        }
    }

    var emptyDetail: String {
        switch self {
        case .pick: String(localized: "Every video has a best take.")
        case .edit: String(localized: "No edits waiting.")
        case .ready: String(localized: "Tap Done in the editor, or pick a best take. It lands here, ready to post.")
        case .shared: String(localized: "Nothing shared yet.")
        }
    }
}
