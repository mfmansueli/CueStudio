//
//  PrompterSheet.swift
//  Cue Studio
//

import Foundation

/// Sheets presented over the prompter.
enum PrompterSheet: Identifiable, Hashable {
    case display
    case camera
    /// Camera settings at "Stop when script ends", from the review's one-time tip (`ScriptEndTip`).
    case cameraAtScriptEnd
    /// "Audio Input", from the microphone pill next to the capture controls.
    case audioInput
    /// "This take": the setup in use and where each value comes from, from the pill next to the
    /// microphone.
    case recordingSetup
    /// Pair or check the remote, without leaving the recording.
    case remote
    /// "Create for", from the platform chip at the top of the camera.
    case destination
    /// Add a script to a freestyle recording: a recent one or a new one.
    case addScript
    /// "New script", without the blank page (there is no editor over the camera).
    case newScript
    case importScript

    var id: String {
        switch self {
        case .display: "display"
        case .camera: "camera"
        case .cameraAtScriptEnd: "cameraAtScriptEnd"
        case .audioInput: "audioInput"
        case .recordingSetup: "recordingSetup"
        case .remote: "remote"
        case .destination: "destination"
        case .addScript: "addScript"
        case .newScript: "newScript"
        case .importScript: "importScript"
        }
    }
}
