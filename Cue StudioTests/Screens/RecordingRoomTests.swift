//
//  RecordingRoomTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// The recorder's storage line: said only while fewer than 10 minutes of the format the camera records still fit.
@Suite("RecordingRoom")
struct RecordingRoomTests {
    private func notice(_ bytes: Int64?, _ resolution: VideoResolution = .uhd4K, codec: VideoCodec = .hevc) -> String? {
        RecordingRoom.notice(available: bytes, resolution: resolution, frameRate: .fps30, codec: codec)
    }

    @Test func plentyOfRoomSaysNothing() {
        #expect(notice(50_000_000_000) == nil)
        #expect(notice(nil) == nil)
    }

    @Test func lowRoomSaysTheMinutesInTheFormatRecorded() {
        // 1.68 GB free, 150 MB kept aside: 1,530 MB, 9 min of 4K at 170 MB a minute.
        #expect(notice(1_680_000_000) == "About 9 min left in 4K")
        // The same room holds 25 min of 1080p: enough, nothing said.
        #expect(notice(1_680_000_000, .hd1080) == nil)
    }

    @Test func theWarningFollowsTheFormatNotAFixedSize() {
        // 4 GB free (3,850 MB usable): 9 min of 4K60 at 400 MB a minute, but 96 min of 720p at 40.
        let fourGB: Int64 = 4_000_000_000
        #expect(RecordingRoom.notice(available: fourGB, resolution: .uhd4K, frameRate: .fps60, codec: .hevc) == "About 9 min left in 4K")
        #expect(RecordingRoom.notice(available: fourGB, resolution: .hd720, frameRate: .fps30, codec: .hevc) == nil)
        // 10 min of 4K30 (1,700 MB + the 150 MB margin) is the edge: nothing said there.
        #expect(notice(1_850_000_000) == nil)
        #expect(RecordingRoom.megabytesPerMinute(resolution: .hd1080, frameRate: .fps30, codec: .h264) == 126)
    }

    @Test func heavierFormatsHoldFewerMinutes() {
        let hevc = RecordingRoom.minutesLeft(available: 1_500_000_000, resolution: .hd1080, frameRate: .fps30, codec: .hevc) ?? 0
        let h264 = RecordingRoom.minutesLeft(available: 1_500_000_000, resolution: .hd1080, frameRate: .fps30, codec: .h264) ?? 0
        let sixty = RecordingRoom.minutesLeft(available: 1_500_000_000, resolution: .hd1080, frameRate: .fps60, codec: .hevc) ?? 0
        #expect(h264 < hevc)
        #expect(sixty < hevc)
    }

    @Test func underAMinuteSaysSo() {
        #expect(notice(200_000_000) == "Less than 1 min left in 4K")
        #expect(notice(100_000_000) == "Less than 1 min left in 4K")
    }
}
