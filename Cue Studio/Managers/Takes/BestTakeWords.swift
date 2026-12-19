//
//  BestTakeWords.swift
//  Cue Studio
//

import Foundation

/// What the star's toast says: where the video went in Takes, and what its button deletes.
nonisolated enum BestTakeWords {
    /// "Marked as best · now in Ready to post", with the section's title; "Marked as best" when the video stays where it was.
    static func marked(movedTo stage: TakeStage?) -> String {
        guard let stage else { return String(localized: "Marked as best") }
        return String(
            localized: "Marked as best · now in \(stage.placeTitle)",
            comment: "Toast after a take is marked as the video's best one and the video moved to another section of the Takes tab. The argument is that section's title: Ready to post, Editing or Finished."
        )
    }

    /// "Back in Pick a take": the star taken off, the video waits to be picked again.
    static func back(in stage: TakeStage) -> String {
        String(
            localized: "Back in \(stage.placeTitle)",
            comment: "Toast after the star is taken off a video's best take: the video is again in that section of the Takes tab. The argument is the section's title, Pick a take."
        )
    }

    /// "Delete 2 other takes · 480 MB": what the tap deletes and the space it gives back.
    static func deleteOthers(_ count: Int, bytes: Int64) -> String {
        String(
            localized: "Delete \(count) other takes · \(bytes.formatted(.byteCount(style: .file).locale(.interface)))",
            comment: "Button in the toast after a take is marked as the video's best one: deletes the video's other takes at once, with Undo. How many takes, then the space they take on the iPhone (480 MB)."
        )
    }

    /// "2 takes deleted", with Undo.
    static func deleted(_ count: Int) -> String {
        String(localized: "\(count) takes deleted", comment: "Toast after the takes that weren't the best one are deleted. Has Undo.")
    }
}
