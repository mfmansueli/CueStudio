//
//  FrontCameraPlacement.swift
//  Cue Studio
//

import Foundation

/// Which edge of the device the front camera sits on, from the hardware model: there is no API for where the lens is. Selfie reads
/// just under the lens; on an iPad whose camera is on the long edge, upright, the lens is beside the screen at mid-height, and the
/// reading line and the text window go to it (owner, 23/11/2026; `ReadingLayout`).
///
/// - Long (landscape) edge: iPad (10th generation) and iPad (A16), iPad Air (M2) and later, iPad Pro (M4) and later, iPad mini (A20 Pro).
///   Apple's spec pages call it the "Landscape 12MP Center Stage camera" and place it "Front, to the right of display" with the USB-C
///   connector at the "Bottom": https://www.apple.com/ipad-pro/specs/, https://www.apple.com/ipad-air/specs/,
///   https://www.apple.com/ipad-11/specs/ (tech specs: https://support.apple.com/en-us/119891 and /119892 iPad Pro (M4),
///   https://support.apple.com/en-us/125406 iPad Pro (M5), https://support.apple.com/en-us/149482 iPad mini (A20 Pro); identifiers:
///   https://everymac.com/devices/by-identifier/all-ipad-model-identifiers.html). So upright the lens is on the right; upside down, on the left;
///   in landscape with the connector on the right (`landscapeRight`), on top.
/// - Short (portrait) edge, on top when upright: every iPhone and Mac, iPad Pro 2018–2022 (A12X, A12Z, M1, M2), iPad Air 3–5,
///   iPad (9th generation) and earlier, iPad mini 5, 6 and A17 Pro.
/// - An iPad this table doesn't know yet is a newer one: every iPad Apple sells since October 2026 has the camera on the long edge.
nonisolated enum FrontCameraPlacement: Equatable, Sendable {
    case shortEdge
    case longEdge

    /// How the interface is turned (UIKit's `UIInterfaceOrientation`, without UIKit).
    enum Orientation: Equatable, Sendable {
        case portrait, portraitUpsideDown, landscapeLeft, landscapeRight
    }

    /// The side of the screen the lens is beside.
    enum Side: Equatable, Sendable {
        case left, right
    }

    /// The models with the camera on the short edge among the identifier families that also have long-edge ones ("iPad13,18" is
    /// the iPad (10th generation), "iPad13,4" an iPad Pro (M1)). Families up to 12 are all short-edge.
    private static let shortEdgeModels: Set<String> = [
        "iPad13,1", "iPad13,2", // iPad Air (4th generation)
        "iPad13,4", "iPad13,5", "iPad13,6", "iPad13,7", "iPad13,8", "iPad13,9", "iPad13,10", "iPad13,11", // iPad Pro (M1)
        "iPad13,16", "iPad13,17", // iPad Air (5th generation)
        "iPad14,1", "iPad14,2", // iPad mini (6th generation)
        "iPad14,3", "iPad14,4", "iPad14,5", "iPad14,6", // iPad Pro (M2)
        "iPad16,1", "iPad16,2", // iPad mini (A17 Pro)
    ]

    /// The placement for a hardware model identifier ("iPad17,3", or the Simulator's `SIMULATOR_MODEL_IDENTIFIER`).
    static func forModel(_ identifier: String) -> FrontCameraPlacement {
        guard identifier.hasPrefix("iPad") else { return .shortEdge }
        let family = identifier.dropFirst("iPad".count).prefix { $0.isNumber }
        guard let major = Int(family) else { return .longEdge }
        if major <= 12 || shortEdgeModels.contains(identifier) { return .shortEdge }
        return .longEdge
    }

    /// This device's, from its hardware model (the simulated one in the Simulator). A Mac running the iPad app reports a Mac's.
    static let current = forModel(DeviceFacts.hardwareModel)

    /// The side of the screen the lens is beside in `orientation`, when it is beside it rather than above or below: only a long-edge
    /// camera, upright or upside down.
    func side(in orientation: Orientation) -> Side? {
        guard self == .longEdge else { return nil }
        switch orientation {
        case .portrait: return .right
        case .portraitUpsideDown: return .left
        case .landscapeLeft, .landscapeRight: return nil
        }
    }
}
