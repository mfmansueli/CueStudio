//
//  RecordingDelegate.swift
//  Cue Studio
//

import AVFoundation
import Synchronization

/// Bridges the movie output's delegate callback to async/await. The callback can arrive before or
/// after someone starts waiting (a recording can also end on its own, e.g. when storage fills up),
/// and more than one can wait (a second Stop while the first waits): each gets the clip.
nonisolated final class RecordingDelegate: NSObject, AVCaptureFileOutputRecordingDelegate, Sendable {
    private struct State {
        var waiting: [CheckedContinuation<RecordedClip?, Never>] = []
        var finished = false
        var clip: RecordedClip?
        /// `stopRecording` was asked for: the end is expected.
        var stopRequested = false
        var onEndedByItself: (@Sendable (RecordedClip?, RecordingEndReason) -> Void)?
    }

    private let state = Mutex(State())
    /// The camera's format while it records (`RecordedClip.resolution`, `frameRate`).
    private let resolution: VideoResolution?
    private let frameRate: FrameRate?

    init(resolution: VideoResolution? = nil, frameRate: FrameRate? = nil) {
        self.resolution = resolution
        self.frameRate = frameRate
    }

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        recordingStarted { output.stopRecording() }
    }

    /// The recording began: a Stop that came before it (tapped the instant the take started, or the creator leaving while the camera
    /// started it) found the movie output not recording yet, so nothing told the output to stop; `stop` does it now. Without it the take
    /// ran on and that Stop waited for a file that never ended (a 303 s take from a Stop right after Record, iPhone 15 Pro, 17/12/2026).
    func recordingStarted(stop: () -> Void) {
        if state.withLock({ $0.stopRequested }) { stop() }
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: (any Error)?
    ) {
        finish(at: outputFileURL, duration: output.recordedDuration.seconds, error: error)
    }

    /// The recording's end as the movie output reports it, apart from the output itself so tests can play it without a
    /// capture session.
    func finish(at url: URL, duration: TimeInterval, error: (any Error)?) {
        // Some errors still leave a complete, playable file.
        let finishedAnyway = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false
        let clip = (error == nil || finishedAnyway)
            ? RecordedClip(url: url, duration: duration, resolution: resolution, frameRate: frameRate) : nil
        typealias Ended = @Sendable (RecordedClip?, RecordingEndReason) -> Void
        let (waiting, endedByItself) = state.withLock { state -> ([CheckedContinuation<RecordedClip?, Never>], Ended?) in
            state.finished = true
            state.clip = clip
            defer { state.waiting = [] }
            return (state.waiting, state.stopRequested ? nil : state.onEndedByItself)
        }
        for continuation in waiting {
            continuation.resume(returning: clip)
        }
        // The system ended it (storage full, an interruption): tell the recorder so it can save the take.
        endedByItself?(clip, RecordingEndReason(error: error))
    }

    /// The creator stopped the take: its end is expected.
    func markStopRequested() {
        state.withLock { $0.stopRequested = true }
    }

    /// Called when the take ends without a stop (storage full, a call).
    func setEndedByItself(_ handler: (@Sendable (RecordedClip?, RecordingEndReason) -> Void)?) {
        state.withLock { $0.onEndedByItself = handler }
    }

    /// Returns when the file is finalized, at once when it already is.
    func waitUntilFinished() async -> RecordedClip? {
        await withCheckedContinuation { continuation in
            let result = state.withLock { state -> RecordedClip?? in
                if state.finished { return .some(state.clip) }
                state.waiting.append(continuation)
                return .none
            }
            if case .some(let clip) = result {
                continuation.resume(returning: clip)
            }
        }
    }
}
