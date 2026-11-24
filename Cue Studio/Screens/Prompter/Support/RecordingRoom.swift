//
//  RecordingRoom.swift
//  Cue Studio
//

import Foundation

/// How many minutes of video still fit on the device in the format the camera records, and the quiet line the recorder shows once the room
/// runs low ("About 9 min left in 4K"). Said only while fewer than `warningMinutes` of that format fit; above it, nothing is said (iOS
/// already shows the app's storage). Measured in minutes rather than bytes, so 4K60 warns earlier than 720p.
nonisolated enum RecordingRoom {
    /// Minutes of the format recorded under which the recorder says how much still fits.
    static let warningMinutes = 10

    /// About how many megabytes a minute of video takes, from what iOS's Camera settings quote for HEVC (720p 40, 1080p 60, 1080p60 90,
    /// 4K24 135, 4K 170, 4K60 400), and H.264 about 2.1 times as much. Rounded up a little, so the minutes promised are there.
    static func megabytesPerMinute(resolution: VideoResolution, frameRate: FrameRate, codec: VideoCodec) -> Double {
        let hevc: Double = switch (resolution, frameRate) {
        case (.hd720, .fps24): 32
        case (.hd720, .fps30): 40
        case (.hd720, .fps60): 60
        case (.hd1080, .fps24): 50
        case (.hd1080, .fps30): 60
        case (.hd1080, .fps60): 90
        case (.uhd4K, .fps24): 135
        case (.uhd4K, .fps30): 170
        case (.uhd4K, .fps60): 400
        }
        return hevc * (codec == .h264 ? 2.1 : 1)
    }

    /// Whole minutes of video `available` bytes still hold; nil when the space can't be read.
    static func minutesLeft(available: Int64?, resolution: VideoResolution, frameRate: FrameRate, codec: VideoCodec) -> Int? {
        guard let available else { return nil }
        let room = max(0, Double(available - StorageSpace.margin)) / 1_000_000
        return Int(room / megabytesPerMinute(resolution: resolution, frameRate: frameRate, codec: codec))
    }

    /// "About 9 min left in 4K", while fewer than `warningMinutes` fit; nil otherwise (or when the space can't be read).
    static func notice(available: Int64?, resolution: VideoResolution, frameRate: FrameRate, codec: VideoCodec) -> String? {
        guard let minutes = minutesLeft(available: available, resolution: resolution, frameRate: frameRate, codec: codec),
              minutes < warningMinutes else { return nil }
        guard minutes >= 1 else { return String(localized: "Less than 1 min left in \(resolution.label)") }
        return String(localized: "About \(minutes) min left in \(resolution.label)")
    }
}
