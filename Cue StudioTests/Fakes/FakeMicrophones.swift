//
//  FakeMicrophones.swift
//  Cue StudioTests
//

@testable import Cue_Studio

@MainActor
final class FakeMicrophones: MicrophoneListing {
    static let iPhone = MicrophoneOption(id: "built-in", name: "iPhone Microphone", detail: "Built-in", isBuiltIn: true)
    static let airPods = MicrophoneOption(id: "airpods-pro", name: "AirPods Pro", detail: "Bluetooth", isHeadset: true)
    static let usbMic = MicrophoneOption(id: "usb-mic", name: "Wireless GO", detail: "USB")

    var inputs: [MicrophoneOption] = [FakeMicrophones.iPhone]
    /// Nil falls back to the built-in mic, like the system does.
    var current: MicrophoneOption?
    private(set) var refreshCount = 0
    /// Every `select`, in order (nil is Automatic).
    private(set) var selected: [String?] = []

    var inputInUse: MicrophoneOption? {
        MicrophoneOption.inUse(current: current, available: inputs)
    }

    func refreshInputs() {
        refreshCount += 1
    }

    func select(_ id: String?) {
        selected.append(id)
    }
}
