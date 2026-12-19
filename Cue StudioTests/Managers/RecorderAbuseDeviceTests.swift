//
//  RecorderAbuseDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

/// The real camera recording the way a creator abuses it (17/12/2026): 30 takes back to back, some stopped the instant they start and
/// some under a second, Stop tapped twice, and a three-minute take. Every take has to end in one playable clip of the length it was held,
/// with the same tracks as the others, and the camera never stays recording. Each clip is deleted at once (a `take-*.mov` left in the
/// temporary folder would come back as a take, `TakeRecovery`). Nothing a take hears is read: only counts, lengths and times.
///
/// Opt-in: `CUE_DEVICE="<iPhone>" scripts/test.sh device RecorderAbuseDeviceTests`.
@MainActor
@Suite("The recorder abused on a real camera", .serialized, .enabled(if: ProcessInfo.processInfo.environment["CUE_RECORDER_ABUSE"] != nil))
struct RecorderAbuseDeviceTests {
    /// How long each take is held, in turn: none (Stop the instant Record lands), a twentieth, a third, one and two seconds.
    private static let holds: [Double] = [0, 0.05, 0.3, 1, 2]

    @Test func thirtyTakesBackToBackEachEndInOnePlayableClip() async throws {
        let camera = try await runningCamera()
        var wrong: [String] = []
        var stops: [Double] = []
        var tracks: Set<String> = []
        var missing: [String] = []
        for round in 0..<30 {
            let held = Self.holds[round % Self.holds.count]
            let asked = try await camera.startRecording()
            if held > 0 { try await Task.sleep(for: .seconds(held)) }
            let stopping = Date()
            let (clip, hung) = await Self.stop(camera)
            stops.append(Date().timeIntervalSince(stopping))
            if hung { wrong.append("take \(round + 1) (\(held) s): Stop didn't end the take in 15 s (the camera closed to end it)") }
            if camera.isRecording { wrong.append("take \(round + 1) (\(held) s): still recording after Stop") }
            guard let clip else {
                // A take stopped before its first frame may have nothing to keep; one held a third of a second or more must.
                missing.append("\(held) s")
                if held >= 0.3 { wrong.append("take \(round + 1) (\(held) s): no clip") }
                if let asked { try? FileManager.default.removeItem(at: asked) }
                continue
            }
            defer { try? FileManager.default.removeItem(at: clip.url) }
            let check = try await Self.inspect(clip.url)
            tracks.insert("\(check.video) video, \(check.audio) sound")
            if check.video != 1 { wrong.append("take \(round + 1) (\(held) s): \(check.video) video tracks") }
            if held >= 0.3, abs(check.duration - held) > 0.7 {
                wrong.append("take \(round + 1): held \(held) s, the file lasts \(String(format: "%.2f", check.duration)) s")
            }
            if let asked, asked != clip.url { try? FileManager.default.removeItem(at: asked) }
        }
        await camera.stop()
        print("RECORDER ABUSE · 30 takes · stop took max \(String(format: "%.2f", stops.max() ?? 0)) s, mean \(String(format: "%.2f", stops.reduce(0, +) / Double(max(stops.count, 1)))) s · tracks \(tracks.sorted()) · no clip for holds \(missing)")
        #expect(tracks.count <= 1, "The takes don't all have the same tracks: \(tracks.sorted())")
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// Stop tapped twice (two calls at once, as a double tap and the pedal can): one clip, the other call ends too, nothing hangs.
    @Test func stopTwiceAtOnceEndsOneTake() async throws {
        let camera = try await runningCamera()
        var wrong: [String] = []
        for round in 0..<5 {
            _ = try await camera.startRecording()
            try await Task.sleep(for: .seconds(1))
            async let first = camera.stopRecording()
            async let second = camera.stopRecording()
            let clips = await [first, second].compactMap { $0 }
            for clip in clips { try? FileManager.default.removeItem(at: clip.url) }
            // Both calls get the take's one file (`RecordingDelegate`); the recorder files it once (`PrompterViewModel.stopRecording`).
            let files = Set(clips.map(\.url))
            if files.count != 1 { wrong.append("round \(round + 1): \(files.count) files from one take") }
            if camera.isRecording { wrong.append("round \(round + 1): still recording") }
        }
        await camera.stop()
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// Three minutes in one take: the file lasts them, with its tracks, and Stop hands it over in a few seconds.
    @Test func aThreeMinuteTakeIsWholeAndHandedOverQuickly() async throws {
        let camera = try await runningCamera()
        _ = try await camera.startRecording()
        var ended: [String] = []
        camera.onRecordingEnded = { _, reason in ended.append("\(reason)") }
        for _ in 0..<18 {
            try await Task.sleep(for: .seconds(10))
            if !camera.isRecording { break }
        }
        let stopping = Date()
        let clip = await camera.stopRecording()
        let handOver = Date().timeIntervalSince(stopping)
        await camera.stop()
        let file = try #require(clip, "No clip after three minutes (ended by itself: \(ended))")
        defer { try? FileManager.default.removeItem(at: file.url) }
        let check = try await Self.inspect(file.url)
        let size = (try? FileManager.default.attributesOfItem(atPath: file.url.path(percentEncoded: false))[.size] as? Int) ?? 0
        let info = ProcessInfo.processInfo
        print("RECORDER ABUSE · 3-minute take · \(String(format: "%.1f", check.duration)) s · \(size / 1_000_000) MB · \(check.video) video, \(check.audio) sound · Stop handed it over in \(String(format: "%.2f", handOver)) s · thermal \(info.thermalState.rawValue) · ended by itself \(ended)")
        #expect(ended.isEmpty, "The take ended by itself: \(ended)")
        #expect(abs(check.duration - 180) < 3, "Three minutes held, the file lasts \(check.duration) s")
        #expect(check.video == 1)
        #expect(handOver < 5, "Stop took \(handOver) s to hand the take over")
    }

    // MARK: - Private

    /// The take's end.
    @MainActor
    private final class Ending {
        var clip: RecordedClip?
        var done = false
    }

    /// Stop, bounded: a Stop that hasn't ended the take in 15 s is a hang. The camera then closes, which stops the movie output and
    /// lets that Stop return, so the suite goes on and the take's file is deleted instead of left for `TakeRecovery`.
    private static func stop(_ camera: CameraManager) async -> (clip: RecordedClip?, hung: Bool) {
        let ending = Ending()
        let task = Task { @MainActor in
            ending.clip = await camera.stopRecording()
            ending.done = true
        }
        let deadline = ContinuousClock.now + .seconds(15)
        while !ending.done, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        guard !ending.done else { return (ending.clip, false) }
        await camera.stop()
        await task.value
        await camera.start(with: CameraSettings())
        return (ending.clip, true)
    }

    /// The camera running, as the recorder opens it.
    private func runningCamera() async throws -> CameraManager {
        let camera = CameraManager()
        await camera.start(with: CameraSettings())
        try #require(camera.status == .running, "The camera didn't start: \(camera.status)")
        // The session's first frames before the first take, as the recorder's countdown gives it.
        try await Task.sleep(for: .seconds(1))
        return camera
    }

    private static func inspect(_ url: URL) async throws -> (video: Int, audio: Int, duration: Double) {
        let asset = AVURLAsset(url: url)
        let video = try await asset.loadTracks(withMediaType: .video).count
        let audio = try await asset.loadTracks(withMediaType: .audio).count
        let duration = try await asset.load(.duration).seconds
        return (video, audio, duration)
    }
}
