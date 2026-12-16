//
//  CameraMountDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// The recorder's picture on a real iPhone, however its cameras are mounted (the front one of the iPhone 17 and later stands upright, so its
/// upright image is at 0° instead of 90°): the preview draws an upright image over the whole space it is given, and a take made with the
/// preview's angle is upright, 9:16 and whole. Prints what the system says. Opt-in, on a device with the interface upright:
/// `CUE_DEVICE=… scripts/test.sh device CameraMountDeviceTests`.
@MainActor
@Suite("Camera mount on this device", .serialized, .enabled(if: ProcessInfo.processInfo.environment["CUE_CAMERA_MOUNT"] != nil))
struct CameraMountDeviceTests {
    /// What the preview told the screen.
    private final class Heard {
        var previewAngle: CGFloat?
        var captureAngle: CGFloat?
        var rects: [CGRect] = []
    }

    @Test(arguments: [CameraLens.front, .wide])
    func theImageFillsTheRecorderAndTheTakeIsUpright(_ lens: CameraLens) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.screen.bounds
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let camera = CameraManager()
        var asked = CameraSettings()
        asked.lens = lens
        asked.resolution = .hd1080
        asked.frameRate = .fps30
        await camera.start(with: asked)
        defer { Task { await camera.stop() } }
        try #require(camera.status == .running, "The camera didn't start: \(camera.status)")
        let device = try #require(camera.activeDeviceID.flatMap { AVCaptureDevice(uniqueID: $0) })
        let format = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let sizes = Set(device.formats.map { CMVideoFormatDescriptionGetDimensions($0.formatDescription) }.map { "\($0.width)×\($0.height)" })
        print("CAMERA MOUNT · \(lens) · \(device.deviceType.rawValue) · format \(format.width)×\(format.height) · has \(sizes.sorted())")

        // As the recorder lays it out: the whole width, 9:16.
        let heard = Heard()
        let space = FrameGeometry.sensorRect(in: window.bounds.size)
        let preview = CameraPreviewUIView()
        preview.onPreviewRotationChange = { heard.previewAngle = $0 }
        preview.onCaptureRotationChange = { heard.captureAngle = $0 }
        preview.onVideoRectChange = { heard.rects.append($0) }
        preview.attach(camera.previewSession)
        print("CAMERA MOUNT · \(lens) · the layer's own angle \(preview.previewLayer.connection?.videoRotationAngle ?? -1)")
        preview.updateDevice(uniqueID: camera.activeDeviceID)
        preview.frame = space
        window.rootViewController?.view.addSubview(preview)
        await Wait.until { heard.previewAngle != nil && !heard.rects.isEmpty }
        try await Task.sleep(for: .seconds(1))
        let angle = try #require(heard.previewAngle)
        print("CAMERA MOUNT · \(lens) · preview \(angle)° · capture \(heard.captureAngle ?? -1)° · space \(space) · image \(heard.rects)")

        // Turned a quarter, the layer says the image's new shape at once: what the recorder relies on when an iPad turns.
        if let connection = preview.previewLayer.connection {
            let turned = (angle + 90).truncatingRemainder(dividingBy: 360)
            if connection.isVideoRotationAngleSupported(turned) {
                connection.videoRotationAngle = turned
                let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
                let atOnce = preview.previewLayer.layerRectConverted(fromMetadataOutputRect: whole)
                try await Task.sleep(for: .milliseconds(700))
                let settled = preview.previewLayer.layerRectConverted(fromMetadataOutputRect: whole)
                print("CAMERA MOUNT · \(lens) · turned to \(turned)° · at once \(atOnce) · settled \(settled)")
                #expect(atOnce.width > atOnce.height)
                #expect(settled.width > settled.height)
                connection.videoRotationAngle = angle
            }
        }

        var metrics = SelfieScreenMetrics(screen: window.bounds.size)
        metrics.videoRect = heard.rects.last
        #expect(!metrics.cameraImageIsLandscape)
        let image = try #require(heard.rects.last)
        #expect(abs(image.width - space.width) <= 2 && abs(image.height - space.height) <= 2, "The image is \(image) in \(space)")

        camera.captureRotationAngle = angle
        try await camera.startRecording()
        try await Task.sleep(for: .seconds(2))
        let clip = try #require(await camera.stopRecording())
        defer { try? FileManager.default.removeItem(at: clip.url) }
        let track = try #require(try await AVURLAsset(url: clip.url).loadTracks(withMediaType: .video).first)
        let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
        let upright = CGRect(origin: .zero, size: size).applying(transform).standardized
        print("CAMERA MOUNT · \(lens) · file \(size) · turned by \(transform) · upright \(upright.size)")
        #expect(upright.size == CGSize(width: 1080, height: 1920))
    }
}
