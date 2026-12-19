//
//  MorphFrames.swift
//  Cue Studio
//

import CoreMedia
import CoreVideo
import Foundation
import os

/// The frames an export draws in place of the recording's at its morphed cuts (`MorphCutPlan`, `MorphCutMaking`), by composition
/// frame. A join's frames are made the first time the compositor asks for one of them, and let go when it asks for another join's:
/// at most one join's six frames are held, never the whole export's. They are the recording's own frames as stored, so the compositor
/// draws them like any other (upright, cropped, the look, the texts and captions on top, once).
nonisolated final class MorphFrames: Equatable, @unchecked Sendable {
    /// Makes a join's frames (`MorphCutPlan.count`, as the recording stores its frames); nil leaves that join a plain cut.
    typealias Make = @Sendable (MorphCutPlan.Join) -> [CVPixelBuffer]?

    let frameRate: Double
    /// The joins that morph, in the order they play.
    let joins: [MorphCutPlan.Join]
    private let make: Make
    /// The join whose frames are held, and its frames (nil: they couldn't be made).
    private let held = OSAllocatedUnfairLock<(index: Int, frames: Frames?)?>(initialState: nil)

    /// The frames of one join, passed between the compositor's requests.
    private final class Frames: @unchecked Sendable {
        let buffers: [CVPixelBuffer]
        init(_ buffers: [CVPixelBuffer]) { self.buffers = buffers }
    }

    init(frameRate: Double, joins: [MorphCutPlan.Join], make: @escaping Make) {
        self.frameRate = frameRate
        self.joins = joins
        self.make = make
    }

    static func == (lhs: MorphFrames, rhs: MorphFrames) -> Bool { lhs === rhs }

    /// The frame to draw at `time` (composition time) in place of the recording's; nil outside a morphed join, or when its frames
    /// couldn't be made (it stays a plain cut).
    func frame(at time: CMTime) -> CVReadOnlyPixelBuffer? {
        let number = Int((time.seconds * frameRate).rounded())
        guard let index = joins.firstIndex(where: { $0.frames.contains(number) }) else { return nil }
        let join = joins[index]
        let frames: Frames?
        if let kept = held.withLock({ $0 }), kept.index == index {
            frames = kept.frames
        } else {
            // Made outside the lock: the compositor draws one frame at a time, and nothing else waits on it.
            let made = make(join).flatMap { $0.count == MorphCutPlan.count ? Frames($0) : nil }
            held.withLock { $0 = (index, made) }
            frames = made
        }
        guard let frames else { return nil }
        return CVReadOnlyPixelBuffer(unsafeBuffer: frames.buffers[number - join.firstFrame])
    }
}
