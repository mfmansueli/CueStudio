//
//  JoinProbeDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
import VideoToolbox
@testable import Cue_Studio

/// The join lab's first look at this iPhone: each take's format (size, frame rate, codec, HDR), how many pauses it has, which takes
/// share a script, and what VideoToolbox's frame processors accept here (sizes, pixel formats). Numbers only, never what is said.
/// Written to `Documents/JoinLab/probe/probe.txt` and printed as `JOIN PROBE …`.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device JoinProbeDeviceTests`.
@MainActor
@Suite(
    "Join lab: what this iPhone has",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(5))
)
struct JoinProbeDeviceTests {
    @Test func whatThisIPhoneHas() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("probe")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        try #require(!takes.isEmpty, "No takes on this iPhone")
        var lines: [String] = []
        for (index, take) in takes.enumerated() {
            lines.append(try await describe(take, index: index))
        }
        lines += scripts()
        lines += processors()
        for line in lines { print("JOIN PROBE \(line)") }
        try lines.joined(separator: "\n").write(to: folder.appending(path: "probe.txt"), atomically: true, encoding: .utf8)
    }

    private func describe(_ take: URL, index: Int) async throws -> String {
        let asset = AVURLAsset(url: take)
        let duration = try await asset.load(.duration).seconds
        var parts = ["take \(index)", String(format: "%.1f s", duration)]
        if let track = try await asset.loadTracks(withMediaType: .video).first {
            let (size, rate, formats, transform) = try await track.load(.naturalSize, .nominalFrameRate, .formatDescriptions, .preferredTransform)
            parts.append("\(Int(size.width))×\(Int(size.height)) at \(String(format: "%.2f", rate)) fps")
            parts.append("rotation a\(transform.a) b\(transform.b) c\(transform.c) d\(transform.d)")
            if let format = formats.first {
                parts.append(JoinLabMedia.fourCC(CMFormatDescriptionGetMediaSubType(format)))
                let extensions = CMFormatDescriptionGetExtensions(format) as? [String: Any] ?? [:]
                parts.append("transfer \(extensions[kCVImageBufferTransferFunctionKey as String] ?? "-")")
                parts.append("bits \(extensions[kCMFormatDescriptionExtension_BitsPerComponent as String] ?? "-")")
            }
            let bitRate = try await track.load(.estimatedDataRate)
            parts.append(String(format: "%.1f Mb/s", bitRate / 1_000_000))
        }
        let sound = try await JoinLabMedia.samples(of: take)
        let levels = JoinLabMedia.levels(sound.samples, rate: sound.rate)
        let pauses = PauseFinder.pauses(levels: levels)
        let lengths = pauses.map(\.duration)
        parts.append(String(format: "floor %.0f dBFS threshold %.0f", PauseFinder.floor(of: levels), PauseFinder.threshold(of: levels)))
        parts.append("pauses \(pauses.count): ≥0.35 s \(lengths.filter { $0 >= 0.35 }.count) · ≥0.6 s \(lengths.filter { $0 >= 0.6 }.count) · ≥1 s \(lengths.filter { $0 >= 1 }.count)")
        return parts.joined(separator: " · ")
    }

    /// Which takes share a script (by position in takes.json, newest file first), never titles.
    private func scripts() -> [String] {
        let library = URL.applicationSupportDirectory.appending(path: "Takes/takes.json")
        guard let data = try? Data(contentsOf: library),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return ["takes.json unreadable"] }
        var groups: [String: Int] = [:]
        for entry in list { groups[(entry["scriptID"] as? String) ?? "none", default: 0] += 1 }
        let counts = groups.values.sorted(by: >).map(String.init).joined(separator: ", ")
        let line = "takes.json \(list.count) takes · per script: \(counts) · freestyle \(groups["none"] ?? 0)"
        return [line]
    }

    private func processors() -> [String] {
        #if targetEnvironment(simulator)
        return ["frame processors: Simulator"]
        #else
        var lines: [String] = []
        let low = VTLowLatencyFrameInterpolationConfiguration.self
        lines.append(
            "low latency interpolation supported \(low.isSupported) · max dimension \(low.maximumDimension(forSpatialScaleFactor: 1) ?? 0)"
                + " · max pixels \(low.maximumPixelCount(forSpatialScaleFactor: 1) ?? 0)"
        )
        for (width, height) in [(1080, 1920), (2160, 3840)] {
            if let config = VTLowLatencyFrameInterpolationConfiguration(frameWidth: width, frameHeight: height, numberOfInterpolatedFrames: 3) {
                lines.append("low latency \(width)×\(height) formats \(config.supportedPixelFormats.map(JoinLabMedia.fourCC))")
            } else {
                lines.append("low latency \(width)×\(height) refused")
            }
            if let config = VTFrameRateConversionConfiguration(
                frameWidth: width, frameHeight: height, usePrecomputedFlow: false, qualityPrioritization: .quality, revision: .revision1
            ) {
                lines.append("frame rate conversion \(width)×\(height) formats \(config.supportedPixelFormats.map(JoinLabMedia.fourCC))")
            } else {
                lines.append("frame rate conversion \(width)×\(height) refused")
            }
            if let config = VTOpticalFlowConfiguration(frameWidth: width, frameHeight: height, qualityPrioritization: .quality, revision: .revision1) {
                lines.append("optical flow \(width)×\(height) formats \(config.supportedPixelFormats.map(JoinLabMedia.fourCC))")
            } else {
                lines.append("optical flow \(width)×\(height) refused")
            }
        }
        lines.append(
            "frame rate conversion supported \(VTFrameRateConversionConfiguration.isSupported)"
                + " · max \(VTFrameRateConversionConfiguration.maximumDimensions.map { "\($0.width)×\($0.height)" } ?? "-")"
                + " · optical flow supported \(VTOpticalFlowConfiguration.isSupported)"
                + " · max \(VTOpticalFlowConfiguration.maximumDimensions.map { "\($0.width)×\($0.height)" } ?? "-")"
                + " · low latency max \(VTLowLatencyFrameInterpolationConfiguration.maximumDimensions.map { "\($0.width)×\($0.height)" } ?? "-")"
        )
        return lines
        #endif
    }
}
