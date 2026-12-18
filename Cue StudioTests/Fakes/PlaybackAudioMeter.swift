//
//  PlaybackAudioMeter.swift
//  Cue StudioTests
//

import AVFAudio
@testable import Cue_Studio

/// Studio's microphone as a recording, what `PlaybackCamera` is to Selfie: whatever a test feeds `tap` reaches Voice Following through
/// the app's own `AudioBufferTap` while Studio listens.
@MainActor
final class PlaybackAudioMeter: AudioLevelMetering {
    let tap = AudioBufferTap()
    private(set) var isMetering = false

    func startMetering() async -> Bool {
        isMetering = true
        return true
    }

    func stopMetering() {
        isMetering = false
    }

    func setAudioHandler(_ handler: (@Sendable (AVAudioPCMBuffer) -> Void)?) {
        tap.setHandler(handler)
    }

    func setLevelHandler(_ handler: (@Sendable (AudioLevelSample) -> Void)?) {
        tap.setLevelHandler(handler)
    }
}
