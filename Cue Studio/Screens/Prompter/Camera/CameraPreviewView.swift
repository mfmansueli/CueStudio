//
//  CameraPreviewView.swift
//  Cue Studio
//

import AVFoundation
import SwiftUI

/// Live camera feed.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let deviceID: String?
    let onCaptureRotationChange: (CGFloat) -> Void
    var onPreviewRotationChange: (CGFloat) -> Void = { _ in }
    let onVideoRectChange: (CGRect) -> Void
    /// True in the practice run: the image fills the view.
    var fillsFrame = false

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.fillsFrame = fillsFrame
        if ProcessInfo.processInfo.isiOSAppOnMac {
            // On a Mac (Cue runs there as an iPad app) giving the layer a running session rebuilds the capture graph and waits for
            // it on the main run loop, which draws SwiftUI again from inside this update: the app hung at full CPU as the camera
            // came up (macOS 27.2.1, 23/11/2026). There the layer gets its session right after this update.
            DispatchQueue.main.async { [weak view, session] in view?.attach(session) }
        } else {
            view.attach(session)
        }
        view.onCaptureRotationChange = onCaptureRotationChange
        view.onPreviewRotationChange = onPreviewRotationChange
        view.onVideoRectChange = onVideoRectChange
        view.updateDevice(uniqueID: deviceID)
        return view
    }

    func updateUIView(_ view: CameraPreviewUIView, context: Context) {
        view.fillsFrame = fillsFrame
        view.onCaptureRotationChange = onCaptureRotationChange
        view.onPreviewRotationChange = onPreviewRotationChange
        view.onVideoRectChange = onVideoRectChange
        view.updateDevice(uniqueID: deviceID)
    }
}
