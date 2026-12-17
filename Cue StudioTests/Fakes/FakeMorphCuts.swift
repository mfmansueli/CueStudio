//
//  FakeMorphCuts.swift
//  Cue StudioTests
//

import AVFoundation
import CoreVideo
import Foundation
@testable import Cue_Studio

/// Morph cuts without the frame processors (the Simulator has none) or the gate: every cut the plan allows morphs (`MorphCutPlan`, at
/// most `MorphCutPlan.limit`), its frames solid white (a color no `TestClip` second has) at the recording's stored size, so an export shows where they went.
nonisolated struct FakeMorphCuts: MorphCutMaking {
    func morphs(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async -> MorphFrames? {
        guard let track = try? await AVURLAsset(url: take).loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize) else { return nil }
        let width = Int(size.width), height = Int(size.height)
        let own = Double(min(width, height))
        let joins = MorphCutPlan.joins(in: plan.drawn, frameRate: frameRate) { _ in max(own, shortSide ?? own) }
        guard !joins.isEmpty else { return nil }
        return MorphFrames(frameRate: frameRate, joins: Array(joins.prefix(MorphCutPlan.limit))) { _ in
            (0..<MorphCutPlan.count).compactMap { _ in Self.white(width: width, height: height) }
        }
    }

    private static func white(width: Int, height: Int) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &made)
        guard let made else { return nil }
        CVPixelBufferLockBaseAddress(made, [])
        defer { CVPixelBufferUnlockBaseAddress(made, []) }
        guard let base = CVPixelBufferGetBaseAddress(made) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(made)
        for y in 0..<height {
            let pixels = base.advanced(by: y * row).assumingMemoryBound(to: UInt8.self)
            for x in 0..<width {
                pixels[x * 4] = 255
                pixels[x * 4 + 1] = 255
                pixels[x * 4 + 2] = 255
                pixels[x * 4 + 3] = 255
            }
        }
        return made
    }
}
