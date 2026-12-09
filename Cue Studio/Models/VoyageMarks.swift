//
//  VoyageMarks.swift
//  Cue Studio
//

import Foundation

/// What the first voyage keeps of its own (the rest it reads from the library, the takes and the shares): its stage, the practice,
/// a skipped Polish, captions or a Clean Up cut made in the editor, the first draft's tip seen and the steps already announced. A step's
/// tip closed with ✕ is closed for the session only (`FirstVoyageService`), so it isn't kept here; Polish's is, as Skip.
nonisolated struct VoyageMarks: Codable, Equatable, Sendable {
    var stage: VoyageStage
    /// The teleprompter played a script (the first flight's practice counts).
    var practiced = false
    /// "Skip" or ✕ on Polish it (an optional step: put away, it stays away).
    var skippedPolish = false
    /// The editor showed captions turned on, or a pause or word cut by Clean Up (`VoyageProgress.isPolished`), in its autosaved
    /// draft too: the take's own edit only changes with Done, and a draft kept for later is the creator's polish all the same.
    var polished = false
    /// The tip on Cue's first draft ("A first draft. Yours to change.") was read: it shows once.
    var sawDraftTip = false
    /// The steps whose "… · Next: …" notice already came (or that never have one), so none is said twice. Saved as `celebrated`, the
    /// name from when the card lit a segment for each.
    var announced: Set<VoyageStep> = []

    init(stage: VoyageStage) {
        self.stage = stage
    }

    private enum CodingKeys: String, CodingKey {
        case stage, practiced, skippedPolish, polished, sawDraftTip
        case announced = "celebrated"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stage = try container.decodeIfPresent(VoyageStage.self, forKey: .stage) ?? .active
        practiced = try container.decodeIfPresent(Bool.self, forKey: .practiced) ?? false
        skippedPolish = try container.decodeIfPresent(Bool.self, forKey: .skippedPolish) ?? false
        polished = try container.decodeIfPresent(Bool.self, forKey: .polished) ?? false
        sawDraftTip = try container.decodeIfPresent(Bool.self, forKey: .sawDraftTip) ?? false
        announced = try container.decodeIfPresent(Set<VoyageStep>.self, forKey: .announced) ?? []
    }
}
