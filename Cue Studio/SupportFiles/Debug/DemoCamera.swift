//
//  DemoCamera.swift
//  Cue Studio
//

#if DEBUG
import AVFoundation

/// A camera that "records" with no hardware (`-uiTestDemoCamera`): it is running at once, a take lasts as long as it is held and ends as
/// a small real video, so UI tests can record, stop and review in the Simulator, which has no camera. Never shipped.
@MainActor
final class DemoCamera: CameraControlling {
    var status: CameraStatus = .running
    private(set) var isRecording = false
    private(set) var activeLens: CameraLens?
    var background = BackgroundEffect()
    var onRecordingEnded: (@MainActor (RecordedClip?, RecordingEndReason) -> Void)?
    private var startedAt: Date?

    func start(with settings: CameraSettings) async { activeLens = settings.lens }

    func apply(_ settings: CameraSettings) async { activeLens = settings.lens }

    func stop() async {}

    @discardableResult
    func startRecording() async throws -> URL? {
        isRecording = true
        startedAt = .now
        return nil
    }

    func stopRecording() async -> RecordedClip? {
        isRecording = false
        let seconds = max(2, Date.now.timeIntervalSince(startedAt ?? .now))
        let url = URL.temporaryDirectory.appending(path: "demo-take-\(UUID().uuidString).mov")
        await SampleVideo.writing(to: url, seconds: 2)
        return RecordedClip(url: url, duration: seconds)
    }

    func setAudioHandler(_ handler: (@Sendable (AVAudioPCMBuffer) -> Void)?) {}

    /// `-uiTestDemoVoice`: the microphone hears a quiet room for two seconds, then someone speaking (words and the short gaps between
    /// them) for as long as it listens, so a UI test can see what the recorder says to a voice (the paused text's hint).
    func setLevelHandler(_ handler: (@Sendable (AudioLevelSample) -> Void)?) {
        levelTask?.cancel()
        levelTask = nil
        guard let handler, Self.speaks else { return }
        levelTask = Task {
            let start = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                let now = ProcessInfo.processInfo.systemUptime
                let elapsed = now - start
                let level: Float = elapsed < 2 ? -60 : (elapsed.truncatingRemainder(dividingBy: 0.5) < 0.4 ? -18 : -45)
                handler(AudioLevelSample(level: level, time: now, duration: 0.05))
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private var levelTask: Task<Void, Never>?
    private static let speaks = ProcessInfo.processInfo.arguments.contains("-uiTestDemoVoice")
}
#endif
