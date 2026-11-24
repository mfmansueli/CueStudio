//
//  CameraLensTests.swift
//  Cue StudioTests
//

import AVFoundation
import Testing
@testable import Cue_Studio

/// Which camera stands in for a missing one, and how a camera plugged in reads (`CameraLens`, `CameraDiscovery`).
@Suite("Camera lens")
struct CameraLensTests {
    /// A missing front camera is never replaced by a back one while a camera facing the creator is plugged in; with none, the back
    /// one stands in and the prompter says so.
    @Test func aCameraPluggedInStandsInForAMissingFront() {
        #expect(CameraLens.front.fallback(among: [.wide, .ultraWide, .external]) == .external)
        #expect(CameraLens.front.fallback(among: [.wide, .ultraWide]) == .wide)
    }

    @Test func theFrontStandsInForACameraUnplugged() {
        #expect(CameraLens.external.fallback(among: [.front, .wide]) == .front)
        #expect(CameraLens.external.fallback(among: [.wide]) == .wide)
        #expect(CameraLens.external.fallback(among: []) == nil)
    }

    /// A back lens this device lacks falls back as before: the first camera there is.
    @Test func aMissingBackLensFallsBackAsBefore() {
        #expect(CameraLens.telephoto.fallback(among: [.front, .wide, .ultraWide]) == .front)
    }

    @Test func anExternalCameraIsNamedAndFacesTheCreator() {
        #expect(CameraLens.external.label == "External camera")
        #expect(!CameraLens.external.isFront)
        #expect(CameraLens.external.rawValue == "external")
        var setup = CreatorSetup()
        setup.lens = .external
        #expect(setup.label(for: .camera) == "External camera")
        setup.lens = .ultraWide
        #expect(setup.label(for: .camera) == "Rear")
    }

    /// The iPhone, the iPad and the Simulator have back cameras; only a Mac doesn't.
    @Test func thisDeviceHasBackCameras() {
        #expect(CameraLens.hasBackCameras)
    }

    /// A Mac has one lens at most, the front: the camera the system prefers, never the same camera twice.
    @Test func aMacHasOneLensAtMost() {
        let cameras = CameraDiscovery.cameras(onMac: true)
        #expect(cameras.count <= 1)
        #expect(cameras.allSatisfy { $0.lens == .front })
    }

    /// The front camera Cue has always used comes first; a Center Stage iPad's front Ultra Wide or the TrueDepth camera only without it.
    @Test func theFrontIsTheWideAngleCameraWhereThereIsOne() {
        let devices: [(name: String, type: AVCaptureDevice.DeviceType)] = [
            ("trueDepth", .builtInTrueDepthCamera), ("ultraWide", .builtInUltraWideCamera), ("wide", .builtInWideAngleCamera),
        ]
        #expect(CameraDiscovery.first(of: CameraDiscovery.frontTypes, in: devices, type: \.type)?.name == "wide")
        #expect(CameraDiscovery.first(of: CameraDiscovery.frontTypes, in: Array(devices.prefix(2)), type: \.type)?.name == "ultraWide")
        #expect(CameraDiscovery.first(of: CameraDiscovery.frontTypes, in: Array(devices.prefix(1)), type: \.type)?.name == "trueDepth")
        let back: [(name: String, type: AVCaptureDevice.DeviceType)] = [("tele", .builtInTelephotoCamera)]
        #expect(CameraDiscovery.first(of: CameraDiscovery.frontTypes, in: back, type: \.type) == nil)
    }

    /// Of the cameras plugged in, the one the system prefers (an iPhone set up as Continuity Camera on a Mac), else the first.
    @Test func thePreferredCameraPluggedInComesFirst() {
        let ids = ["usb", "continuity"]
        #expect(CameraDiscovery.preferring("continuity", in: ids, id: { $0 }) == "continuity")
        #expect(CameraDiscovery.preferring("faceTime", in: ids, id: { $0 }) == "usb")
        #expect(CameraDiscovery.preferring(nil, in: [String](), id: { $0 }) == nil)
        #expect(CameraDiscovery.externalTypes.contains(.external) && CameraDiscovery.externalTypes.contains(.continuityCamera))
    }
}
