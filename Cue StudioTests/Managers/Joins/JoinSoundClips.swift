//
//  JoinSoundClips.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation

/// A join as a clip to watch: the take's stretch `first` (seconds of the take), then from `second` on for as long as the joined
/// sound lasts, at 30 frames a second (each frame the take's nearest), 720 wide and upright.
@MainActor
enum JoinSoundClips {
    static func write(take: URL, first: (TimeInterval, TimeInterval), second: TimeInterval, sound: [Float], rate: Double, to url: URL) async throws {
        let frames = JoinLabFrames()
        let orientation = try await JoinLabMedia.orientation(of: take)
        let length = Double(sound.count) / rate
        let firstLength = first.1 - first.0
        let read = try await JoinLabMedia.frames(of: take, from: first.0, to: first.1)
            + JoinLabMedia.frames(of: take, from: second, to: second + length - firstLength + 0.1)
        guard !read.isEmpty else { return }
        var pictures: [CVPixelBuffer] = []
        for index in 0..<Int(length * 30) {
            let time = Double(index) / 30
            let source = time < firstLength ? first.0 + time : second + time - firstLength
            let nearest = read.min { abs($0.time - source) < abs($1.time - source) } ?? read[0]
            pictures.append(try frames.upright(nearest.buffer, orientation: orientation, width: 720))
        }
        try await JoinClipWriter.write(frames: pictures, sound: sound, rate: rate, to: url, context: frames.context)
    }
}
