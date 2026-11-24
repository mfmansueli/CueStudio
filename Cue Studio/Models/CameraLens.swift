//
//  CameraLens.swift
//  Cue Studio
//

import Foundation

/// A camera to record with (`CameraDiscovery` says which one each is on this device). The front lens and the external one face the
/// creator; the others are the back cameras. Never saved as `external`: the lens is a Creator Setup field, which keeps front or back
/// (`SessionSetupService`), and neither the remote nor the Apple Watch is told the lens.
nonisolated enum CameraLens: String, Codable, CaseIterable, Identifiable, Sendable {
    case front, wide, ultraWide, telephoto
    /// A camera plugged in: a USB-C (UVC) one on an iPad. A Mac's cameras are all its front lens (`CameraDiscovery`).
    case external

    var id: String { rawValue }

    var label: String {
        switch self {
        case .front: String(localized: "Front")
        case .wide: String(localized: "Back · Wide")
        case .ultraWide: String(localized: "Back · Ultra Wide")
        case .telephoto: String(localized: "Back · Telephoto")
        case .external: String(localized: "External camera")
        }
    }

    /// The second line in the lens list. "TrueDepth" under Front only where the front camera is one (Face ID): iPads without it have
    /// a plain front camera, said by its name alone (nil). An external camera's is its own name (`CameraManager.detail(of:)`).
    func detail(hasTrueDepth: Bool) -> String? {
        switch self {
        case .front: hasTrueDepth ? String(localized: "TrueDepth") : nil
        case .wide: "1×"
        case .ultraWide: "0.5×"
        case .telephoto: String(localized: "Zoom")
        case .external: nil
        }
    }

    var isFront: Bool { self == .front }

    /// What stands in when this device doesn't have this lens now (`available`): a camera facing the creator for the other one (the
    /// front for an external camera unplugged, one plugged in for a missing front) before a back one, else the first there is. The
    /// prompter says a fallback ("No Front · Using Back · Wide", `PrompterViewModel.noticeCaptureFallbacks`): never a silent one.
    func fallback(among available: [CameraLens]) -> CameraLens? {
        switch self {
        case .front where available.contains(.external): .external
        case .external where available.contains(.front): .front
        default: available.first
        }
    }

    /// A Mac (Cue runs there as an iPad app) has no back camera: one lens, the front, which is the camera the system prefers
    /// (`CameraDiscovery`). Nothing to flip to, and no back lens to start with.
    static var hasBackCameras: Bool { !ProcessInfo.processInfo.isiOSAppOnMac }
}
