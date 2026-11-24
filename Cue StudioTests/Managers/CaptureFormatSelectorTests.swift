//
//  CaptureFormatSelectorTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

@Suite("CaptureFormatSelector")
struct CaptureFormatSelectorTests {
    private let formats = [
        CaptureFormatCandidate(width: 1280, height: 720, maxFrameRate: 60, isStandardPixelFormat: true),
        CaptureFormatCandidate(width: 1920, height: 1080, maxFrameRate: 30, isStandardPixelFormat: true),
        CaptureFormatCandidate(width: 1920, height: 1080, maxFrameRate: 60, isStandardPixelFormat: true),
        CaptureFormatCandidate(width: 1920, height: 1080, maxFrameRate: 60, isStandardPixelFormat: false),
        CaptureFormatCandidate(width: 3840, height: 2160, maxFrameRate: 30, isStandardPixelFormat: true),
    ]

    @Test func picksTheLeastDemandingExactFormat() {
        #expect(CaptureFormatSelector.bestIndex(in: formats, resolution: .hd1080, frameRate: .fps30) == 1)
    }

    @Test func prefersStandardOverHDR() {
        #expect(CaptureFormatSelector.bestIndex(in: formats, resolution: .hd1080, frameRate: .fps60) == 2)
    }

    @Test func fallsBackToTheLargestSmallerFormatAtTheFrameRate() {
        #expect(CaptureFormatSelector.bestIndex(in: formats, resolution: .uhd4K, frameRate: .fps60) == 2)
    }

    @Test func nothingWhenNoFormatReachesTheFrameRate() {
        let slow = [CaptureFormatCandidate(width: 1920, height: 1080, maxFrameRate: 30, isStandardPixelFormat: true)]
        #expect(CaptureFormatSelector.bestIndex(in: slow, resolution: .hd1080, frameRate: .fps60) == nil)
    }

    /// What the chip and the recommendation say: the quality the camera really records (an iPad's front camera has no 4K at 60).
    @Test func recordableResolutionIsTheFormatPicked() {
        #expect(CaptureFormatSelector.recordableResolution(in: formats, resolution: .uhd4K, frameRate: .fps30) == .uhd4K)
        #expect(CaptureFormatSelector.recordableResolution(in: formats, resolution: .uhd4K, frameRate: .fps60) == .hd1080)
        #expect(CaptureFormatSelector.recordableResolution(in: formats, resolution: .hd720, frameRate: .fps60) == .hd720)
        #expect(CaptureFormatSelector.recordableResolution(in: [], resolution: .hd1080, frameRate: .fps30) == nil)
    }
}
