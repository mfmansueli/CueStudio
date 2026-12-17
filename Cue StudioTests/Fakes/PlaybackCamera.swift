//
//  PlaybackCamera.swift
//  Cue StudioTests
//

import AVFAudio
import Foundation
@testable import Cue_Studio

/// A camera whose microphone is a recording: `play(_:)` feeds it through the app's own
/// `AudioBufferTap` in real time, so Voice Following hears it exactly as it hears the capture
/// session in Selfie mode.
@MainActor
final class PlaybackCamera: CameraControlling {
    var status: CameraStatus = .running
    private(set) var isRecording = false
    var activeLens: CameraLens? = .front
    var background = BackgroundEffect()
    var onRecordingEnded: (@MainActor (RecordedClip?, RecordingEndReason) -> Void)?
    let tap = AudioBufferTap()
    /// Set, a take that stops gives a clip (with no file behind it) to save.
    var givesClips = false

    func start(with settings: CameraSettings) async {}
    func apply(_ settings: CameraSettings) async {}
    func stop() async {}

    @discardableResult
    func startRecording() async throws -> URL? {
        isRecording = true
        return nil
    }

    func stopRecording() async -> RecordedClip? {
        isRecording = false
        guard givesClips else { return nil }
        return RecordedClip(url: URL.temporaryDirectory.appending(path: "playback-\(UUID().uuidString).mov"), duration: 20)
    }

    func setAudioHandler(_ handler: (@Sendable (AVAudioPCMBuffer) -> Void)?) {
        tap.setHandler(handler)
    }

    func setLevelHandler(_ handler: (@Sendable (AudioLevelSample) -> Void)?) {
        tap.setLevelHandler(handler)
    }

    /// Starts the recording. Returns the uptime at which its first buffer's audio begins.
    func play(_ fixture: SpeechFixture) -> (start: TimeInterval, playback: AudioPlayback) {
        let playback = AudioPlayback(fixture) { [tap] buffer in tap.receive(buffer) }
        return (playback.start(), playback)
    }
}
