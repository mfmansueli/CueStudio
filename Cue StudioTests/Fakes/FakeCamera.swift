//
//  FakeCamera.swift
//  Cue StudioTests
//

import AVFAudio
@testable import Cue_Studio

@MainActor
final class FakeCamera: CameraControlling {
    var status: CameraStatus = .running
    var interruption: CameraInterruption?
    private(set) var isRecording = false
    /// Nil until started; then the lens asked for, unless a test says this device lacks it.
    var activeLens: CameraLens?
    var background = BackgroundEffect()
    var onRecordingEnded: (@MainActor (RecordedClip?, RecordingEndReason) -> Void)?
    var missingLenses: Set<CameraLens> = []
    var failsToRecord = false
    var clipDuration: TimeInterval = 42
    /// The format the camera "really" recorded in, when it differs from the one asked for.
    var deliveredResolution: VideoResolution?
    var deliveredFrameRate: FrameRate?
    /// The best quality the camera in use can record (an iPad's front camera: 1080p); nil records what is asked.
    var bestRecordable: VideoResolution?
    /// Where the next clip is (a fresh name in the temporary folder when nil).
    var clipURL: URL?
    /// Set, `start(with:)` waits until `finishStarting()`, the way the capture session takes a moment to run.
    var holdsStart = false
    private var heldStart: CheckedContinuation<Void, Never>?
    /// Runs while a take is starting, before it records (the creator leaving then).
    var whileStarting: (@MainActor () async -> Void)?
    /// Runs while a take is stopping, before its clip comes back (a second Stop then).
    var whileStopping: (@MainActor () async -> Void)?
    private(set) var recordingsStopped = 0
    /// Like the capture engine when the system ended the take just as Stop came: the recorder is told it ended on its own,
    /// and Stop then gets the same clip.
    var endsByItselfWhileStopping: RecordingEndReason?
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var appliedSettings: [CameraSettings] = []
    private(set) var startedSettings: [CameraSettings] = []
    private(set) var recordingsStarted = 0
    private(set) var audioHandler: (@Sendable (AVAudioPCMBuffer) -> Void)?
    private(set) var levelHandler: (@Sendable (AudioLevelSample) -> Void)?

    func start(with settings: CameraSettings) async {
        startCount += 1
        startedSettings.append(settings)
        useLens(settings.lens)
        if holdsStart {
            await withCheckedContinuation { heldStart = $0 }
        }
    }

    /// Lets a held start return.
    func finishStarting() {
        heldStart?.resume()
        heldStart = nil
    }

    func apply(_ settings: CameraSettings) async {
        appliedSettings.append(settings)
        useLens(settings.lens)
    }

    /// Like the capture engine: a lens this device lacks falls back to the front camera.
    private func useLens(_ lens: CameraLens) {
        activeLens = missingLenses.contains(lens) ? .front : lens
    }

    func stop() async {
        stopCount += 1
    }

    @discardableResult
    func startRecording() async throws -> URL? {
        if failsToRecord { throw CaptureEngineError.notRunning }
        await whileStarting?()
        recordingsStarted += 1
        isRecording = true
        return clipURL
    }

    func stopRecording() async -> RecordedClip? {
        recordingsStopped += 1
        await whileStopping?()
        isRecording = false
        let url = clipURL ?? URL.temporaryDirectory.appending(path: "fake-take-\(UUID().uuidString).mov")
        let clip = RecordedClip(url: url, duration: clipDuration, resolution: deliveredResolution, frameRate: deliveredFrameRate)
        if let reason = endsByItselfWhileStopping { onRecordingEnded?(clip, reason) }
        return clip
    }

    func recordableResolution(_ resolution: VideoResolution, frameRate: FrameRate) -> VideoResolution? {
        guard let bestRecordable else { return nil }
        return VideoResolution.allCases.firstIndex(of: resolution)! > VideoResolution.allCases.firstIndex(of: bestRecordable)! ? bestRecordable : resolution
    }

    func setAudioHandler(_ handler: (@Sendable (AVAudioPCMBuffer) -> Void)?) {
        audioHandler = handler
    }

    func setLevelHandler(_ handler: (@Sendable (AudioLevelSample) -> Void)?) {
        levelHandler = handler
    }

    /// A microphone buffer `duration` long at `level` dBFS, arriving at `time`.
    func hear(level: Float, at time: TimeInterval, duration: TimeInterval = 1024.0 / 48_000) {
        levelHandler?(AudioLevelSample(level: level, time: time, duration: duration))
    }
}
