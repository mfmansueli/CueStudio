//
//  SpeechFixture+Slice.swift
//  Cue StudioTests
//

import AVFAudio
import Foundation
import Testing
@testable import Cue_Studio

/// Part of a recording, for a creator who reads on from some word after the text was put somewhere else
/// (`VoiceFollowingRelockDeviceTests`): the buffers from the end of the word before `first` to the end of the word before `end`, with
/// silence before and after. Word times keep their indices, moved to the slice's own clock.
extension SpeechFixture {
    func slice(from first: Int, to end: Int? = nil, lead: TimeInterval = 0.5, tail: TimeInterval = 1.5) throws -> SpeechFixture {
        let last = min(end ?? wordEnds.count, wordEnds.count)
        let from = first > 0 ? wordEnds[min(first, wordEnds.count) - 1] + 0.02 : max(0, speechOnset - 0.1)
        let to = last >= wordEnds.count ? duration : wordEnds[max(0, last - 1)] + 0.15
        let firstBuffer = min(buffers.count, Int(from / bufferDuration))
        let lastBuffer = min(buffers.count, max(firstBuffer, Int((to / bufferDuration).rounded(.up))))
        let before = try Self.silence(lead)
        let start = Double(before.count) * bufferDuration
        let shift = start - Double(firstBuffer) * bufferDuration
        return SpeechFixture(
            language: language, script: script,
            buffers: before + Array(buffers[firstBuffer..<lastBuffer]) + (try Self.silence(tail)),
            speechOnset: start, wordEnds: wordEnds.map { $0 + shift }, lead: start
        )
    }

    /// Capture-sized buffers of silence.
    static func silence(_ seconds: TimeInterval) throws -> [SendableBuffer] {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true))
        let count = Int((seconds * sampleRate / Double(framesPerBuffer)).rounded())
        return try (0..<count).map { _ in
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: framesPerBuffer))
            buffer.frameLength = framesPerBuffer
            buffer.int16ChannelData?[0].update(repeating: 0, count: Int(framesPerBuffer))
            return SendableBuffer(buffer)
        }
    }
}
