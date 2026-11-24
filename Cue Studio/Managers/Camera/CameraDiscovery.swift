//
//  CameraDiscovery.swift
//  Cue Studio
//

import AVFoundation

/// Which camera each lens is, asked of AVFoundation in one place (`CaptureEngine`).
///
/// - Front: the wide-angle front camera Cue has always used (Center Stage iPads publish one too, beside their front Ultra Wide),
///   else any front camera a discovery finds (the front Ultra Wide, the TrueDepth camera). Never a back one.
/// - Back: the wide, Ultra Wide and telephoto cameras the device has.
/// - External: a camera plugged in, a USB-C (UVC) one on an iPad; the one the system prefers first.
/// - A Mac, where Cue runs as an iPad app, answers its own camera for the front and for the back alike (it was offered twice,
///   23/11/2026): there Cue has one lens, the front, and it is the camera the system prefers (`systemPreferredCamera`: an iPhone set
///   up as Continuity Camera when there is one, else the one the creator last chose, its own), else its own, else one plugged in. A
///   Mac names Continuity and USB cameras only to an app that asks (Info.plist `NSCameraUseContinuityCameraDeviceType` and
///   `NSCameraUseExternalDeviceType`).
nonisolated enum CameraDiscovery {
    /// The front cameras, in the order Cue takes them.
    static let frontTypes: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTrueDepthCamera]
    /// The cameras plugged in.
    static let externalTypes: [AVCaptureDevice.DeviceType] = [.external, .continuityCamera]

    /// The lenses this device has now, each with its camera, in `CameraLens.allCases` order.
    static func cameras(onMac: Bool = ProcessInfo.processInfo.isiOSAppOnMac) -> [(lens: CameraLens, device: AVCaptureDevice)] {
        if onMac { return macCamera().map { [(.front, $0)] } ?? [] }
        var found: [(lens: CameraLens, device: AVCaptureDevice)] = []
        for lens in CameraLens.allCases {
            guard let device = candidate(for: lens), !found.contains(where: { $0.device.uniqueID == device.uniqueID }) else { continue }
            found.append((lens, device))
        }
        return found
    }

    /// A Mac's one camera: the system's choice, its own, or one plugged in.
    private static func macCamera() -> AVCaptureDevice? {
        AVCaptureDevice.systemPreferredCamera
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.DiscoverySession(deviceTypes: externalTypes, mediaType: .video, position: .unspecified).devices.first
    }

    private static func candidate(for lens: CameraLens) -> AVCaptureDevice? {
        switch lens {
        case .front:
            AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) ?? first(
                of: frontTypes,
                in: AVCaptureDevice.DiscoverySession(deviceTypes: frontTypes, mediaType: .video, position: .front).devices,
                type: \.deviceType
            )
        case .wide: AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        case .ultraWide: AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
        case .telephoto: AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
        case .external:
            preferring(
                AVCaptureDevice.systemPreferredCamera?.uniqueID,
                in: AVCaptureDevice.DiscoverySession(deviceTypes: externalTypes, mediaType: .video, position: .unspecified).devices,
                id: \.uniqueID
            )
        }
    }

    /// Of `devices`, the first of the first type in `order` that has one.
    static func first<Device>(of order: [AVCaptureDevice.DeviceType], in devices: [Device], type: (Device) -> AVCaptureDevice.DeviceType) -> Device? {
        for wanted in order {
            if let device = devices.first(where: { type($0) == wanted }) { return device }
        }
        return nil
    }

    /// The device the system prefers (`preferredID`) when it is one of `devices`, else the first.
    static func preferring<Device>(_ preferredID: String?, in devices: [Device], id: (Device) -> String) -> Device? {
        devices.first { id($0) == preferredID } ?? devices.first
    }
}
