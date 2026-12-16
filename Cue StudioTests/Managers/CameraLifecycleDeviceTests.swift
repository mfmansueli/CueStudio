//
//  CameraLifecycleDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import ObjectiveC
import Testing
@testable import Cue_Studio

/// The real camera opened and closed faster than it starts (✕ right after Record, Selfie to Studio and back), and a take running when the
/// session stops on an error and can't start again. The Simulator has no camera, so only an iPhone shows either. Each clip is deleted at
/// once (a `take-*.mov` left in the temporary folder would come back as a take, `TakeRecovery`).
///
/// Opt-in: `CUE_DEVICE="<iPhone>" scripts/test.sh device CameraLifecycleDeviceTests`.
@MainActor
@Suite("The camera opened, closed and stopped by an error", .serialized, .enabled(if: ProcessInfo.processInfo.environment["CUE_CAMERA_LIFECYCLE"] != nil))
struct CameraLifecycleDeviceTests {
    /// How long after the start the stop comes: the session takes from a few tenths of a second to a second to run.
    private static let delays = [0, 5, 20, 60, 120, 200, 300, 450]

    @Test func aStopWhileTheCameraStartsLeavesItStopped() async throws {
        var wrong: [String] = []
        for delay in Self.delays {
            let camera = CameraManager()
            let start = Task { await camera.start(with: CameraSettings()) }
            try await Task.sleep(for: .milliseconds(delay))
            await camera.stop()
            await start.value
            try await Task.sleep(for: .milliseconds(300))
            if camera.status == .running || camera.previewSession.isRunning {
                wrong.append("stop \(delay) ms after the start: status \(camera.status), session running \(camera.previewSession.isRunning)")
            }
            // Opened again, the status says what the session does: `.running` over a stopped session is a black preview.
            await camera.start(with: CameraSettings())
            if camera.status != .running || !camera.previewSession.isRunning {
                wrong.append("opened again (\(delay) ms): status \(camera.status), session running \(camera.previewSession.isRunning)")
            }
            await camera.stop()
            camera.previewSession.stopRunning()
        }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    /// A second prompter opened and closed while the first one still closes: the last call wins.
    @Test func aPrompterOpenedAndClosedWhileAnotherClosesLeavesTheCameraStopped() async throws {
        let camera = CameraManager()
        await camera.start(with: CameraSettings())
        try #require(camera.status == .running, "The camera didn't start: \(camera.status)")
        let closing = Task { await camera.stop() }
        await Task.yield()
        let opening = Task { await camera.start(with: CameraSettings()) }
        await Task.yield()
        await camera.stop()
        await closing.value
        await opening.value
        try await Task.sleep(for: .milliseconds(300))
        #expect(camera.status != .running && !camera.previewSession.isRunning, "status \(camera.status), session running \(camera.previewSession.isRunning)")
        camera.previewSession.stopRunning()
    }

    /// The session really stops under a take and posts its runtime error; only the failed restart is forced (`startRunning` does nothing).
    /// The recorder must hear that the take ended, with the clip when there is one, or it goes on saying REC.
    @Test func aTakeRunningWhenTheCameraFailsIsHandedToTheRecorder() async throws {
        var wrong: [String] = []
        // The notice after the session stopped, or this many milliseconds into its stopping.
        for notice in [nil, nil, 0, 1, 5, 20, 60] as [Int?] {
            let camera = CameraManager()
            await camera.start(with: CameraSettings())
            try #require(camera.status == .running, "The camera didn't start: \(camera.status)")
            try await Task.sleep(for: .seconds(1))
            var ends: [RecordedClip?] = []
            camera.onRecordingEnded = { clip, _ in ends.append(clip) }
            let file = try #require(try await camera.startRecording())
            defer { try? FileManager.default.removeItem(at: file) }
            try await Task.sleep(for: .seconds(2))
            let restore = try Self.sessionsCannotStart()
            let session = camera.previewSession
            let stopping = Task.detached { session.stopRunning() }
            if let notice { try await Task.sleep(for: .milliseconds(notice)) } else { await stopping.value }
            NotificationCenter.default.post(name: AVCaptureSession.runtimeErrorNotification, object: session)
            try await Task.sleep(for: .seconds(3))
            restore()
            let size = (try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.size] as? Int) ?? 0
            if ends.count != 1 || ends.first.flatMap({ $0 }) == nil {
                wrong.append("notice \(notice.map(String.init) ?? "after the stop"): the recorder heard \(ends.count) ends, status \(camera.status), file \(size) bytes")
            }
            await camera.stop()
        }
        #expect(wrong.isEmpty, "\(wrong.joined(separator: "\n"))")
    }

    // MARK: - Private

    /// Makes `AVCaptureSession.startRunning` do nothing, as when the media services are down; the returned closure puts it back.
    private static func sessionsCannotStart() throws -> () -> Void {
        let method = try #require(class_getInstanceMethod(AVCaptureSession.self, #selector(AVCaptureSession.startRunning)))
        let nothing: @convention(block) (AnyObject) -> Void = { _ in }
        let original = method_setImplementation(method, imp_implementationWithBlock(nothing))
        return { _ = method_setImplementation(method, original) }
    }
}
