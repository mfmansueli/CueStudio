//
//  RetakeAudioDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Synchronization
import Testing
import UIKit
@testable import Cue_Studio

/// A take, its review playing it (the review sets the playback audio session, so the Ring/Silent switch doesn't mute it), then Retake: the
/// camera kept running under the review and is started again, as `PrompterViewModel.retake` does. Does the second take still record sound,
/// and does Voice Following still hear the microphone? Both takes' audio is measured from the files, and the microphone's live levels
/// during the second one are counted. What it saw is written to Documents/RetakeAudio.txt (on a device the test's output isn't kept). Each
/// clip is deleted at once (a `take-*.mov` left in the temporary folder would come back as a take, `TakeRecovery`).
///
/// Opt-in and on a device, in a room with some sound: `CUE_DEVICE="<iPhone>" scripts/test.sh device RetakeAudioDeviceTests`.
@MainActor
@Suite("A retake after the review played", .serialized, .enabled(if: ProcessInfo.processInfo.environment["CUE_RETAKE_AUDIO"] != nil))
struct RetakeAudioDeviceTests {
    private struct Loudness {
        let hasTrack: Bool
        let peak: Double
        let rms: Double

        var line: String {
            guard hasTrack else { return "no audio track" }
            return "peak \(String(format: "%.1f", peak)) dBFS · rms \(String(format: "%.1f", rms)) dBFS"
        }
    }

    @Test func aRetakeAfterTheReviewPlayedRecordsSound() async throws {
        let session = AVAudioSession.sharedInstance()
        let camera = CameraManager()
        await camera.start(with: CameraSettings())
        defer { Task { await camera.stop() } }
        try #require(camera.status == .running, "The camera didn't start: \(camera.status)")
        try await Task.sleep(for: .seconds(1))
        let categoryAtStart = session.category.rawValue

        let first = try await Self.recordTwoSeconds(camera)
        defer { try? FileManager.default.removeItem(at: first) }

        // The review: its playback session, and the take playing for a moment (`ReviewPlayback.play`).
        await PlaybackAudioManager().prepareForPlayback()
        let player = AVPlayer(url: first)
        player.play()
        try await Task.sleep(for: .seconds(1.5))
        player.pause()
        let categoryInReview = session.category.rawValue

        // Retake: the camera, still running under the review, is started again (`enter(.selfie)`).
        await camera.start(with: CameraSettings())
        try await Task.sleep(for: .seconds(1))
        let categoryAtRetake = session.category.rawValue
        let levels = Mutex((count: 0, loudest: -Float.infinity))
        camera.setLevelHandler { sample in levels.withLock { $0 = ($0.count + 1, max($0.loudest, sample.level)) } }
        let second = try await Self.recordTwoSeconds(camera)
        defer { try? FileManager.default.removeItem(at: second) }
        camera.setLevelHandler(nil)
        let heard = levels.withLock { $0 }

        let before = try await Self.loudness(of: first)
        let after = try await Self.loudness(of: second)
        let report = """
            RETAKE AUDIO · \(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)
            audio session: \(categoryAtStart) at the first take · \(categoryInReview) in the review · \(categoryAtRetake) at the retake
            first take: \(before.line)
            retake after the review played: \(after.line)
            microphone levels during the retake: \(heard.count) · loudest \(String(format: "%.1f", heard.loudest)) dBFS
            """
        try? report.write(to: URL.documentsDirectory.appending(path: "RetakeAudio.txt"), atomically: true, encoding: .utf8)
        let firstHasSound = before.hasTrack && before.peak > -90
        #expect(firstHasSound, "The first take has no sound to compare with: \(report)")
        guard firstHasSound else { return }
        #expect(after.hasTrack && after.peak > -90, "\(report)")
        #expect(heard.count > 0, "\(report)")
    }

    // MARK: - Private

    private static func recordTwoSeconds(_ camera: CameraManager) async throws -> URL {
        try await camera.startRecording()
        try await Task.sleep(for: .seconds(2))
        let clip = try #require(await camera.stopRecording())
        return clip.url
    }

    /// The loudest sample and the average level of the file's sound, in dB below full scale (digital silence is -∞).
    private static func loudness(of url: URL) async throws -> Loudness {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            return Loudness(hasTrack: false, peak: -.infinity, rms: -.infinity)
        }
        let duration = try await asset.load(.duration).seconds
        let samples = try await ReversedSound.samples(of: asset, track: track, span: TimeSpan(start: 0, end: duration))?.samples ?? []
        var peak: Float = 0
        var squares = 0.0
        for sample in samples {
            peak = max(peak, abs(sample))
            squares += Double(sample * sample)
        }
        let count = samples.count
        func decibels(_ value: Double) -> Double { value > 0 ? 20 * log10(value) : -.infinity }
        return Loudness(hasTrack: true, peak: decibels(Double(peak)), rms: decibels(count > 0 ? (squares / Double(count)).squareRoot() : 0))
    }
}
