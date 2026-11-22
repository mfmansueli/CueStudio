//
//  AutomaticMicrophoneTests.swift
//  Cue StudioTests
//

import AVFAudio
import Testing
@testable import Cue_Studio

/// Automatic records and listens past connected AirPods: with them in the case or on the desk, the teleprompter heard nothing
/// (a 15 Pro, 22/11/2026).
@Suite("AutomaticMicrophone")
struct AutomaticMicrophoneTests {
    private let iPhone = MicrophoneOption(id: "Built-In Microphone", name: "iPhone", port: .builtInMic)
    private let airPods = MicrophoneOption(id: "airpods", name: "AirPods Pro", port: .bluetoothHFP)
    private let dji = MicrophoneOption(id: "dji-usb", name: "DJI Mic", port: .usbAudio)
    private let wired = MicrophoneOption(id: "wired", name: "EarPods", port: .headsetMic)

    @Test func aBluetoothHeadsetIsAHeadsetAndNothingElseIs() {
        #expect(airPods.isHeadset)
        #expect(MicrophoneOption(id: "le", name: "Buds", port: .bluetoothLE).isHeadset)
        #expect(!iPhone.isHeadset)
        #expect(!dji.isHeadset)
        #expect(!wired.isHeadset)
    }

    @Test func withoutAHeadsetTheSystemPicks() {
        #expect(AutomaticMicrophone.input(among: [iPhone]) == nil)
        #expect(AutomaticMicrophone.input(among: [iPhone, dji]) == nil)
        #expect(AutomaticMicrophone.headsetLeftOut(among: [iPhone, dji]) == nil)
    }

    @Test func connectedAirPodsLeaveTheIPhoneMicListening() {
        #expect(AutomaticMicrophone.input(among: [airPods, iPhone]) == iPhone)
        #expect(AutomaticMicrophone.headsetLeftOut(among: [airPods, iPhone]) == airPods)
    }

    @Test func anotherConnectedMicComesBeforeTheIPhones() {
        #expect(AutomaticMicrophone.input(among: [iPhone, airPods, dji]) == dji)
        #expect(AutomaticMicrophone.input(among: [airPods, iPhone, wired]) == wired)
    }

    /// Nothing else to listen with: the headset stays, and there is nothing to say.
    @Test func aHeadsetAloneStays() {
        #expect(AutomaticMicrophone.input(among: [airPods]) == nil)
        #expect(AutomaticMicrophone.headsetLeftOut(among: [airPods]) == nil)
    }
}
