//
//  MorphCut4KDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Cue_Studio

#if !targetEnvironment(simulator)
/// Morph cuts in a 4K export (1.0.4), on a link to one of this iPhone's takes with a face (only read; as `MorphCutExportDeviceTests`).
/// The frame processors refuse 2160 × 3840, so a morph is made at the recording's own size; an export never scales a recording up, so a
/// 4K export of a 1080p take is drawn at 1080p and its morphs must be the 1080p export's frames.
/// For 10 and 40 pauses cut out of 30 s (a take shorter than 34 s played twice): the 4K export plain and with the morphs decided in the
/// background, timed, the memory it grew to at most, the heat after it, and the quality of a morph's middle frame against the same
/// frame of the 1080p export (PSNR of the 4K frame brought to 1080p, next to a real frame's half a second before). How many of the
/// iPhone's takes are 4K recordings with a face is counted (a 4K recording keeps the plain cut: not measured here).
///
/// GO, set before measuring: each morph adds at most 1.2 s to a 4K export; the memory grows at most 300 MB more than the plain
/// export's; the heat is no worse than fair after the 40 cuts; the morph's PSNR is within 1 dB of the real frame's; the length
/// doesn't change (0.05 s). Printed as `JOIN 4K …` and in `Documents/JoinLab/morph-4k/4k.txt`, with the frames as PNG.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device MorphCut4KDeviceTests`.
@MainActor
@Suite(
    "Join lab: morph cuts in a 4K export",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(10))
)
struct MorphCut4KDeviceTests {
    private struct Exported {
        let seconds: Double
        let length: Double
        let peak: Int
        let url: URL
    }

    private func export(_ take: URL, edit: TakeEdit, shortSide: CGFloat, answers: JoinAnswers?) async throws -> Exported {
        let service = if let answers {
            VideoExportService(
                sounds: RecordingSoundCache(), morphCuts: MorphCutMaker(answers: answers),
                cutPicker: PauseCutPicker(answers: answers)
            )
        } else {
            VideoExportService(sounds: RecordingSoundCache(), morphCuts: nil, cutPicker: nil)
        }
        let before = Self.footprint()
        let sampler = Task.detached {
            var peak = 0
            while !Task.isCancelled {
                peak = max(peak, Self.footprint())
                try? await Task.sleep(for: .milliseconds(50))
            }
            return peak
        }
        let started = ContinuousClock.now
        let output = try await service.export(
            videoAt: take, options: ExportOptions(aspect: .portrait, edit: edit, shortSide: shortSide, frameRate: 30)
        )
        let seconds = (ContinuousClock.now - started) / .seconds(1)
        sampler.cancel()
        let peak = await sampler.value
        return Exported(
            seconds: seconds, length: try await AVURLAsset(url: output).load(.duration).seconds, peak: max(0, peak - before), url: output
        )
    }

    @Test func fourKWithTenAndFortyCuts() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("morph-4k")
        let takes = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(takes) }
        var lines: [String] = []
        func log(_ line: String) {
            print("JOIN 4K \(line)")
            lines.append(line)
        }
        defer { try? lines.joined(separator: "\n").write(to: folder.appending(path: "4k.txt"), atomically: true, encoding: .utf8) }
        var sizes: [Int: Int] = [:]
        for take in takes {
            if let recording = await JoinFrameReader.recording(at: take) { sizes[min(recording.width, recording.height), default: 0] += 1 }
        }
        let fourK = try await JoinLabMedia.withFace(
            await Self.filter(takes) { min($0.width, $0.height) >= 2160 }, shortest: 5
        ).count
        log("takes by short side: \(sizes.sorted { $0.key < $1.key }.map { "\($0.key) px × \($0.value)" }.joined(separator: ", ")); 4K with a face: \(fourK)")
        let catalog = JoinLabMedia.catalog()
        let preferred = catalog.indices.filter { catalog[$0].labCase == 1 } + Array(takes.indices)
        // 34 s or more, else the longest of 17 s or more, played twice (itself, then as a clip), as `MorphCutExportDeviceTests`.
        let withFace = try await JoinLabMedia.withFace(preferred.filter { $0 < takes.count }.map { takes[$0] }, shortest: 17)
        guard let take = withFace.first(where: { $0.duration >= 34 }) ?? withFace.max(by: { $0.duration < $1.duration }) else {
            try Test.cancel("No take of 17 s or more with a face on this iPhone: not validated")
        }
        var copy: ClipSource?
        if take.duration < 34 {
            copy = ClipSource(fileName: try EditMediaFiles.link(take.url), duration: take.duration, title: "Again")
            copy?.id = UUID()
        }
        defer { if let copy { try? FileManager.default.removeItem(at: EditMediaFiles.url(for: copy.fileName)) } }
        guard let recording = await JoinFrameReader.recording(at: take.url), min(recording.width, recording.height) <= 1080 else {
            try Test.cancel("The take with a face is above 1080p: not this case")
        }
        let thermal = MotionAnalysisDeviceTests.name(ProcessInfo.processInfo.thermalState)
        log("take \(String(format: "%.0f", take.duration)) s\(copy == nil ? "" : ", played twice"), \(recording.width)×\(recording.height); thermal \(thermal)")
        for cuts in [10, 40] {
            let edit = MorphCutExportDeviceTests.edit(duration: take.duration, cuts: cuts, copy: copy)
            let plain = try await export(take.url, edit: edit, shortSide: 2160, answers: nil)
            try? FileManager.default.removeItem(at: plain.url)
            let answers = JoinAnswers()
            let started = ContinuousClock.now
            await JoinPreparation.prepare(edit, take: take.url, picker: PauseCutPicker(answers: answers), morphs: MorphCutMaker(answers: answers))
            let background = (ContinuousClock.now - started) / .seconds(1)
            let slid = PauseCutSlide.applying(
                await PauseCutPicker(answers: answers).slides(for: edit, take: take.url, frameRate: 30, cap: 0), to: edit
            )
            let plan = RenderPlan(slid, purpose: .export(burnsInCaptions: false, shortSide: 2160, frameRate: 30))
            let joins = await MorphCutMaker(answers: answers).morphs(for: plan, take: take.url, frameRate: 30, shortSide: 2160)?.joins ?? []
            let morphed = try await export(take.url, edit: edit, shortSide: 2160, answers: answers)
            defer { try? FileManager.default.removeItem(at: morphed.url) }
            let added = joins.isEmpty ? 0 : (morphed.seconds - plain.seconds) / Double(joins.count)
            log(String(
                format: "%d cuts, %d morph: 4K plain %.1f s (memory +%@), with morphs %.1f s (memory +%@), %.2f s more each; "
                    + "decided in the background %.1f s; length %.2f and %.2f s; thermal %@",
                cuts, joins.count, plain.seconds, Self.megabytes(plain.peak), morphed.seconds, Self.megabytes(morphed.peak), added,
                background, plain.length, morphed.length, MotionAnalysisDeviceTests.name(ProcessInfo.processInfo.thermalState)
            ))
            #expect(abs(plain.length - morphed.length) < 0.05)
            #expect(added <= 1.2, "each morph adds \(added) s to a 4K export")
            #expect(morphed.peak - plain.peak <= 300 * 1_048_576, "the morphs grow the memory \(Self.megabytes(morphed.peak - plain.peak)) more")
            guard cuts == 10, let join = joins.first else { continue }
            let hd = try await export(take.url, edit: edit, shortSide: 1080, answers: answers)
            defer { try? FileManager.default.removeItem(at: hd.url) }
            // The morph's middle frame (the third made), and a real frame half a second before.
            let middle = (Double(join.firstFrame) + 2.5) / 30
            for (name, time) in [("morph", middle), ("real", middle - 0.5)] {
                let big = try await Self.frame(of: morphed.url, at: time), small = try await Self.frame(of: hd.url, at: time)
                #expect(big.width == small.width && big.height == small.height, "the 4K export of a 1080p take is \(big.width)×\(big.height)")
                Self.save(big, to: folder.appending(path: "\(name)-4k.png"))
                Self.save(small, to: folder.appending(path: "\(name)-1080.png"))
                log(String(format: "%@ frame at %.2f s: PSNR of the 4K export brought to 1080p against the 1080p export %.1f dB", name, time,
                           Self.psnr(big, small)))
            }
        }
        log("thermal at the end \(MotionAnalysisDeviceTests.name(ProcessInfo.processInfo.thermalState))")
        #expect(ProcessInfo.processInfo.thermalState.rawValue <= ProcessInfo.ThermalState.fair.rawValue)
    }

    // MARK: - Helpers

    private static func filter(_ takes: [URL], _ keep: (JoinFrameReader.Recording) -> Bool) async -> [URL] {
        var kept: [URL] = []
        for take in takes {
            if let recording = await JoinFrameReader.recording(at: take), keep(recording) { kept.append(take) }
        }
        return kept
    }

    private static func frame(of url: URL, at seconds: Double) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }

    /// Both drawn in grey at the smaller one's size; the peak signal-to-noise ratio between them.
    private static func psnr(_ a: CGImage, _ b: CGImage) -> Double {
        let width = min(a.width, b.width), height = min(a.height, b.height)
        func grey(_ image: CGImage) -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: width * height)
            pixels.withUnsafeMutableBytes { raw in
                let context = CGContext(
                    data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
                )
                context?.interpolationQuality = .high
                context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            return pixels
        }
        let x = grey(a), y = grey(b)
        let squared = zip(x, y).reduce(0.0) { sum, pair in
            let difference = Double(pair.0) - Double(pair.1)
            return sum + difference * difference
        } / Double(x.count)
        return squared == 0 ? 99 : 10 * log10(255 * 255 / squared)
    }

    private static func save(_ image: CGImage, to url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    nonisolated private static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }

    private static func megabytes(_ bytes: Int) -> String {
        String(format: "%.0f MB", Double(bytes) / 1_048_576)
    }
}
#endif
