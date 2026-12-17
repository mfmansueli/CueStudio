//
//  ColorMatchDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import CoreImage
import Foundation
import Testing
@testable import Cue_Studio

/// Colour at a join on this iPhone's takes (links, only read): how different the skin and the background look (ΔE2000) across a
/// pause inside one take and between two takes recorded on different days, and what a gain per channel (`ColorMatch`) fitted on
/// one pair of frames does to another pair (held out). Sheets in `Documents/JoinLab/color`; printed as `JOIN COLOR …`.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device ColorMatchDeviceTests`.
@MainActor
@Suite(
    "Join lab: colour match",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(5))
)
struct ColorMatchDeviceTests {
    private let frames = JoinLabFrames()

    /// A frame's patches: the skin (between the eyes and the mouth) and six of the background (corners and sides), linear sRGB.
    private struct Patches {
        var skin: ColorMatch.RGB
        /// One per `backgroundRegions`, nil where the person covers it.
        var background: [ColorMatch.RGB?]
        var buffer: CVPixelBuffer
        var face: CGRect
    }

    private static let backgroundRegions = [
        CGRect(x: 0.03, y: 0.85, width: 0.15, height: 0.1), CGRect(x: 0.82, y: 0.85, width: 0.15, height: 0.1),
        CGRect(x: 0.03, y: 0.6, width: 0.1, height: 0.1), CGRect(x: 0.87, y: 0.6, width: 0.1, height: 0.1),
        CGRect(x: 0.03, y: 0.35, width: 0.08, height: 0.1), CGRect(x: 0.89, y: 0.35, width: 0.08, height: 0.1),
    ]

    private func mean(_ image: CIImage) -> ColorMatch.RGB {
        var pixel = [Float](repeating: 0, count: 4)
        let average = image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
        frames.context.render(
            average, toBitmap: &pixel, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf,
            colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
        )
        return ColorMatch.RGB(r: Double(min(1, max(0, pixel[0]))), g: Double(min(1, max(0, pixel[1]))), b: Double(min(1, max(0, pixel[2]))))
    }

    private func region(_ image: CIImage, _ rect: CGRect) -> CIImage {
        let extent = image.extent
        return image.cropped(to: CGRect(
            x: extent.minX + rect.minX * extent.width, y: extent.minY + rect.minY * extent.height, width: rect.width * extent.width,
            height: rect.height * extent.height
        ))
    }

    private func patches(_ take: URL, at time: TimeInterval) async throws -> Patches? {
        let orientation = try await JoinLabMedia.orientation(of: take)
        guard let read = try await JoinLabMedia.frames(of: take, from: time, to: time + 0.05).first else { return nil }
        let buffer = try frames.upright(read.buffer, orientation: orientation, width: 540)
        guard let face = frames.face(in: buffer) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        let box = face.box
        let skin = CGRect(x: box.minX + box.width * 0.3, y: box.minY + box.height * 0.3, width: box.width * 0.4, height: box.height * 0.2)
        return Patches(skin: mean(region(image, skin)), background: background(image, face: box), buffer: buffer, face: box)
    }

    private func corrected(_ buffer: CVPixelBuffer, gains: ColorMatch.RGB) throws -> CVPixelBuffer {
        let image = CIImage(cvPixelBuffer: buffer).applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: gains.r, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: gains.g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: gains.b, w: 0),
        ])
        var made: CVPixelBuffer?
        CVPixelBufferCreate(
            nil, CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer), kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &made
        )
        guard let made else { throw CocoaError(.featureUnsupported) }
        frames.context.render(image, to: made)
        return made
    }

    /// The background patches the person leaves free: the head with some hair and the shoulders below it are left out (a close
    /// framing covers the sides, 17/12).
    private func background(_ image: CIImage, face box: CGRect) -> [ColorMatch.RGB?] {
        let head = box.insetBy(dx: -box.width * 0.25, dy: -box.height * 0.3)
        let body = CGRect(x: box.minX - box.width * 0.6, y: 0, width: box.width * 2.2, height: box.minY)
        return Self.backgroundRegions.map { $0.intersects(head) || $0.intersects(body) ? nil : mean(region(image, $0)) }
    }

    /// The background patches both frames show, side by side.
    private func shared(_ a: Patches, _ b: Patches) -> [(ColorMatch.RGB, ColorMatch.RGB)] {
        zip(a.background, b.background).compactMap { pair in pair.0.flatMap { first in pair.1.map { (first, $0) } } }
    }

    private func deltas(_ a: Patches, _ b: Patches) -> (skin: Double, background: Double) {
        let both = shared(a, b)
        let background = both.isEmpty ? -1 : both.map { ColorMatch.deltaE($0.0, $0.1) }.reduce(0, +) / Double(both.count)
        return (ColorMatch.deltaE(a.skin, b.skin), background)
    }

    @Test func colourAcrossPausesAndTakes() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("color")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        let catalog = JoinLabMedia.catalog()
        var lines: [String] = []
        func log(_ line: String) {
            print("JOIN COLOR \(line)")
            lines.append(line)
        }
        // Each take at its start and its end: the start fits a correction, the end judges it (held out).
        var samples: [Int: (fit: Patches, check: Patches)] = [:]
        let began = ContinuousClock.now
        for (index, take) in takes.prefix(20).enumerated() {
            let duration = try await AVURLAsset(url: take).load(.duration).seconds
            guard let fit = try await patches(take, at: 1.5), let check = try await patches(take, at: max(2, duration - 1.5)) else {
                log("\(catalog[index].label): no face")
                continue
            }
            let drift = deltas(fit, check)
            log(String(
                format: "%@ within itself (start against end) · skin ΔE %.2f · background ΔE %.2f", catalog[index].label, drift.skin, drift.background
            ))
            samples[index] = (fit, check)
        }
        var sheet: [[CIImage]] = []
        // B (the later recording) brought to A (the earlier), for each pair a creator joins.
        for pair in JoinLabMedia.pairs(catalog) {
            if ContinuousClock.now - began > .seconds(230) { break }
            guard let first = samples[pair.from], let second = samples[pair.to] else { continue }
            let a = first, b = second
            let before = deltas(a.check, b.check)
            let skinGains = ColorMatch.gains(from: [b.fit.skin], to: [a.fit.skin])
            let common = shared(b.fit, a.fit)
            let both = ColorMatch.gains(
                from: [b.fit.skin] + common.map(\.0), to: [a.fit.skin] + common.map(\.1), weights: [3] + Array(repeating: 1, count: common.count)
            )
            let opening = String(
                format: "%@ → %@ · before skin ΔE %.2f background ΔE %.2f", catalog[pair.to].label, catalog[pair.from].label, before.skin,
                before.background
            )
            var parts = [opening]
            var row = [CIImage(cvPixelBuffer: a.check.buffer), CIImage(cvPixelBuffer: b.check.buffer)]
            for (name, gains) in [("skin gains", skinGains), ("skin+background gains", both)] {
                let fixed = try corrected(b.check.buffer, gains: gains)
                let image = CIImage(cvPixelBuffer: fixed)
                let box = b.check.face
                let skin = CGRect(x: box.minX + box.width * 0.3, y: box.minY + box.height * 0.3, width: box.width * 0.4, height: box.height * 0.2)
                let after = deltas(a.check, Patches(skin: mean(region(image, skin)), background: background(image, face: box), buffer: fixed, face: box))
                parts.append(String(
                    format: "%@ (%.2f %.2f %.2f) after skin ΔE %.2f background ΔE %.2f", name, gains.r, gains.g, gains.b, after.skin, after.background
                ))
                row.append(image)
            }
            log(parts.joined(separator: " · "))
            sheet.append(row)
        }
        try frames.writeSheet(sheet, tile: 180, tileHeight: 320, to: folder.appending(path: "color-sheet.jpg"))
        try lines.joined(separator: "\n").write(to: folder.appending(path: "color.txt"), atomically: true, encoding: .utf8)
    }
}
