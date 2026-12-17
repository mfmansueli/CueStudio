//
//  JoinFace.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// A face as a join sees it in one frame (upright picture, 0…1 with the origin at the bottom left, as Vision gives it): where it is,
/// how big, where it turns, and how open the eyes and the mouth are. Two frames whose faces are alike join without a visible jump.
nonisolated struct JoinFace: Equatable, Sendable {
    var box: CGRect
    /// Radians; nil when Vision didn't say.
    var yaw: Double?
    var roll: Double?
    var pitch: Double?
    /// Eye height over eye width, each eye (about 0.25–0.4 open, under 0.15 closed).
    var leftEye: Double
    var rightEye: Double
    /// Inner lips' height over their width (0 closed).
    var mouth: Double

    var eyes: Double { (leftEye + rightEye) / 2 }

    /// How far the face moves from `self` to `other`, in face widths (the center), plus how much its size changes (0 the same).
    func shift(to other: JoinFace) -> (move: Double, scale: Double) {
        let width = max(0.01, (box.width + other.box.width) / 2)
        let move = hypot(other.box.midX - box.midX, other.box.midY - box.midY) / width
        let scale = abs(log(max(0.01, other.box.width) / max(0.01, box.width)))
        return (move, scale)
    }

    /// How much the head turns from `self` to `other` (radians, the largest of yaw, roll and pitch that both have).
    func turn(to other: JoinFace) -> Double {
        let pairs = [(yaw, other.yaw), (roll, other.roll), (pitch, other.pitch)]
        return pairs.compactMap { pair in pair.0.flatMap { a in pair.1.map { abs($0 - a) } } }.max() ?? 0
    }

    /// One number for how unlike two faces are: the move (face widths), the size change, the turn (a tenth of a radian
    /// counts like a tenth of a face width) and the mouth (open against closed counts as a quarter face width).
    func distance(to other: JoinFace) -> Double {
        let shift = shift(to: other)
        return shift.move + shift.scale + turn(to: other) + abs(mouth - other.mouth) * 0.5
    }
}
