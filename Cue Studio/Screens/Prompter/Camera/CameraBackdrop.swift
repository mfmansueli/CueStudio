//
//  CameraBackdrop.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// The camera feed, or a calm placeholder that says why there is none. The feed fills `sensorRect`,
/// never the whole screen: the preview is the recorded image, and the rest of the screen stays black.
/// With a background effect on, its frames cover the feed (the recording keeps the camera's image;
/// the effect goes with the take). The practice run records nothing, so there the feed fills the screen.
/// While the screen is recorded or mirrored the feed carries Cue's mark on the free plan (`CaptureWatermark`).
struct CameraBackdrop: View {
    /// Where the sensor image goes on screen (`FrameGeometry.sensorRect(in:)`).
    let sensorRect: CGRect
    /// Where the preview layer actually drew the image, in screen points.
    var onVideoRectChange: (CGRect) -> Void = { _ in }
    /// The angle the preview turns the image by, once the camera runs; nil when the live image goes.
    var onPreviewAngleChange: (CGFloat?) -> Void = { _ in }
    /// The practice run: the feed covers the whole screen instead of showing the recorded frame.
    var fillsScreen = false
    /// Where the free plan's mark goes while the screen is recorded (its centre, from the top of the screen), clear of the
    /// text window and the controls.
    var captureMarkY: CGFloat?

    @Environment(CameraManager.self) private var camera
    @Environment(\.openURL) private var openURL
    @SceneCaptured private var isSceneCaptured

    var body: some View {
        ZStack {
            switch camera.status {
            case .running, .starting, .idle:
                if camera.status == .running {
                    feed.transition(.opacity)
                    // A call or Split View took the camera: said over the still picture, which stays in place for when it comes back.
                    if let interruption = camera.interruption {
                        message(title: interruption.title, detail: interruption.detail, showsSettings: false)
                            .transition(.opacity)
                    }
                } else {
                    CameraFeedPlaceholder()
                }
            case .unauthorized:
                message(
                    title: String(localized: "Camera access is off"),
                    detail: String(localized: "Allow Camera and Microphone in Settings to record."),
                    showsSettings: true
                )
            case .unavailable:
                message(
                    title: String(localized: "No camera here"),
                    detail: String(localized: "No camera found · Studio mode still works"),
                    showsSettings: false
                )
            case .failed(let reason):
                message(title: String(localized: "The camera stopped"), detail: reason, showsSettings: false)
            }
            #if DEBUG
            // Over any state: the Simulator's camera never runs.
            if let scene = Self.standInScene {
                scene
                    .frame(width: sensorRect.width, height: sensorRect.height)
                    .position(x: sensorRect.midX, y: sensorRect.midY)
                    .accessibilityHidden(true)
            }
            #endif
        }
        // The whole camera area is signed on the free plan while the screen is recorded, whatever it shows.
        .captureWatermarked(isSceneCaptured, markY: captureMarkY)
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.3), value: camera.status)
        .animation(.easeOut(duration: 0.3), value: camera.interruption)
    }

    /// The live image and the background effect's frames over it. Hidden, the preview stays in place: its rotation
    /// coordinator keeps a take that is recording upright.
    private var feed: some View {
        ZStack {
            Color.black
            CameraPreviewView(
                session: camera.previewSession,
                deviceID: camera.activeDeviceID,
                onCaptureRotationChange: { camera.captureRotationAngle = $0 },
                onPreviewRotationChange: { angle in
                    camera.previewRotationAngle = angle
                    onPreviewAngleChange(angle)
                },
                onVideoRectChange: onVideoRectChange,
                fillsFrame: fillsScreen
            )
            .onDisappear { onPreviewAngleChange(nil) }
            .frame(width: sensorRect.width, height: sensorRect.height)
            .position(x: sensorRect.midX, y: sensorRect.midY)
            if camera.background.isActive, let frame = camera.backgroundFrame {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: sensorRect.width, height: sensorRect.height)
                    .position(x: sensorRect.midX, y: sensorRect.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    #if DEBUG
    /// UI tests: the Simulator has no camera, so `-uiTestCameraScene <RRGGBB>` puts a scene of that colour where the picture goes, to measure
    /// what is drawn over the camera against its worst case (`FFFFFF`, a white wall in daylight).
    private static let standInScene: Color? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uiTestCameraScene"), arguments.indices.contains(index + 1),
              let hex = UInt32(arguments[index + 1], radix: 16) else { return nil }
        return Color(hex: hex)
    }()
    #endif

    private func message(title: String, detail: String, showsSettings: Bool) -> some View {
        ZStack {
            CameraFeedPlaceholder()
            VStack(spacing: 10) {
                Image(systemName: "video.slash")
                    .cueFont(.title)
                    .foregroundStyle(Palette.ink2)
                Text(title).cueFont(.headline, weight: .semibold)
                Text(detail)
                    .cueFont(.subheadline)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                if showsSettings {
                    Button("Open Settings") { openURL.openAppSettings(.camera) }
                        .buttonStyle(.cueGlass(.compact, expands: false))
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 40)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("camera.unavailableMessage")
        }
    }
}
