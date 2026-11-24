//
//  QRScannerSheet.swift
//  Cue Studio
//

import AVFoundation
import SwiftUI
import VisionKit

/// "Scan the code": the camera reads the QR code on the teleprompter. Where scanning isn't available (the Simulator, no camera) it says
/// so and points to the code in letters; with camera access off it says that, with Open Settings.
struct QRScannerSheet: View {
    let onScan: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported, DataScannerViewController.isAvailable {
                    QRScannerView(onScan: onScan)
                        .ignoresSafeArea(edges: .bottom)
                } else if cameraIsOff {
                    ContentUnavailableView {
                        Label("Camera access is off", systemImage: "camera")
                    } description: {
                        Text("Scan the code with the Camera app, or enter the letters under it.")
                    } actions: {
                        Button("Open Settings") { openURL.openAppSettings(.camera) }
                            .buttonStyle(.cueSecondary(.compact, expands: false))
                            .accessibilityIdentifier("qrScanner.openSettings")
                    }
                } else {
                    ContentUnavailableView(
                        "Can't scan here", systemImage: "qrcode.viewfinder",
                        description: Text("Scan the code with the Camera app, or enter the letters under it.")
                    )
                }
            }
            .navigationTitle("Scan the code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    /// The creator turned the camera off for Cue (or it is restricted): the scanner can't run, and Settings can turn it back on.
    private var cameraIsOff: Bool {
        [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
    }
}
