//
//  AutomaticMicrophone.swift
//  Cue Studio
//

import Foundation

/// What Automatic records and listens with: the mic the system picks (the one connected last), except a Bluetooth headset's. AirPods are
/// mostly connected to listen, in their case or on the desk, not spoken into, and their mic is call audio: with them connected the
/// teleprompter heard nothing and stood still (a 15 Pro, 22/11/2026). So with a headset connected, Automatic takes another connected mic
/// (wired, USB, a wireless receiver), else the iPhone's; a creator who wants the AirPods picks them (the recorder's toast has Undo).
nonisolated enum AutomaticMicrophone {
    /// The input Automatic asks for; nil leaves the system's pick (no headset connected, or nothing else to use).
    static func input(among available: [MicrophoneOption]) -> MicrophoneOption? {
        guard available.contains(where: \.isHeadset) else { return nil }
        return available.first { !$0.isHeadset && !$0.isBuiltIn } ?? available.first(where: \.isBuiltIn)
    }

    /// The headset Automatic leaves out, for the recorder's notice.
    static func headsetLeftOut(among available: [MicrophoneOption]) -> MicrophoneOption? {
        guard input(among: available) != nil else { return nil }
        return available.first(where: \.isHeadset)
    }
}
