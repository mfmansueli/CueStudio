//
//  CameraPressure.swift
//  Cue Studio
//

import AVFoundation

/// How hard the camera is pushed (heat, power, another app beside Cue: `AVCaptureDevice.systemPressureState`), and what Cue does about it
/// before the system shuts the camera down: the frame rate steps down at `serious` (30 fps) and further at `critical` (24 fps), and comes
/// back when it eases. At `critical` the camera area also says the device needs to cool down, and no new take starts
/// (`CameraInterruption.systemPressure`); a take already recording keeps going at the lower rate. Apple's advice:
/// https://developer.apple.com/documentation/avkit/accessing-the-camera-while-multitasking-on-ipad ("Respond to system pressure").
nonisolated enum CameraPressure: Equatable, Sendable {
    case normal
    case serious
    case critical

    init(level: AVCaptureDevice.SystemPressureState.Level) {
        switch level {
        case .serious: self = .serious
        case .critical, .shutdown: self = .critical
        default: self = .normal
        }
    }

    /// The frame rate the camera runs at when `asked` is wanted under this pressure: never faster than asked.
    func frameRate(for asked: FrameRate) -> FrameRate {
        let ceiling: FrameRate = switch self {
        case .normal: .fps60
        case .serious: .fps30
        case .critical: .fps24
        }
        return asked.rawValue <= ceiling.rawValue ? asked : ceiling
    }
}
