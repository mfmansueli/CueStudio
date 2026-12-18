//
//  PartsPlacement.swift
//  Cue Studio
//

import Foundation

/// Where a part recorded after the video was put together goes in (decision 6, 17/12/2026): at its place in the script while the clips
/// still play in the script's order, at the end once the creator has reordered them. Pure.
nonisolated enum PartsPlacement {
    /// The clip a new part goes before. `positions`: each clip's part in the script (nil for a clip that is no part: a photo, a video
    /// from Photos), in the edit's order; `position`: the new part's.
    static func index(for position: Int, among positions: [Int?]) -> Int {
        guard isInScriptOrder(positions) else { return Int.max }
        return positions.firstIndex { ($0 ?? -1) > position } ?? Int.max
    }

    /// The clips that are parts play in the script's order (clips cut from one part follow each other).
    static func isInScriptOrder(_ positions: [Int?]) -> Bool {
        let parts = positions.compactMap { $0 }
        return zip(parts, parts.dropFirst()).allSatisfy { $0 <= $1 }
    }

    /// The parts of `video` that are new to an edit: none of their takes plays in it, and none was ever offered (a part the creator
    /// took out or left unticked never comes back). Each with its place in the script.
    static func newParts(of video: TakeParts, playing: Set<UUID>, seen: Set<UUID>) -> [(position: Int, take: Take)] {
        video.parts.enumerated().compactMap { position, part in
            let all = [part.take] + part.tries
            guard !all.contains(where: { playing.contains($0.id) || seen.contains($0.id) }) else { return nil }
            return (position, part.take)
        }
    }
}
