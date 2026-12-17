//
//  RoomToneTrack.swift
//  Cue Studio
//

import AVFoundation
import Foundation

/// The room's sound under an export's cuts between two recordings (`RoomTonePlan`): one short file of every cut's piece, one after
/// the other, and where each plays. The composition lays them on a sound track of their own (`EditedComposition`); the export
/// deletes the file when it ends.
nonisolated struct RoomToneTrack: Hashable, Sendable {
    struct Piece: Hashable, Sendable {
        /// Where it is in the file, how long, and where it plays in the video (seconds).
        let start: TimeInterval
        let duration: TimeInterval
        let at: TimeInterval
    }

    let url: URL
    let pieces: [Piece]

    static let rate = 44_100.0

    /// The pieces for `joins`, each covering the dip at its cut (`dip` seconds on each side, `EditedComposition.cutFade`) and
    /// rising as the sound before falls, then falling as the sound after rises (constant power), its room going from the one
    /// before to the one after. `take` is the take's video and `sounds` the sounds the recordings play with (Studio Voice's,
    /// which has no room left in it). Nil when no piece could be made.
    static func make(for joins: [RoomTonePlan.Join], in edit: TakeEdit, take: URL, sounds: RecordingSounds, dip: TimeInterval) async -> RoomToneTrack? {
        guard !joins.isEmpty, dip > 0 else { return nil }
        func file(_ id: UUID?) -> URL? {
            if let treated = sounds.file(for: id) { return treated }
            guard let id else { return take }
            return edit.sources.first { $0.id == id }.map { EditMediaFiles.url(for: $0.fileName) }
        }
        let count = Int((2 * dip * rate).rounded())
        let half = count / 2
        var samples: [Float] = []
        var pieces: [Piece] = []
        for join in joins {
            guard !Task.isCancelled else { return nil }
            var heardA: [Float]?, heardB: [Float]?
            if let url = file(join.before.recording) { heardA = await quiet(of: join.before, in: url, before: true) }
            if let url = file(join.after.recording) { heardB = await quiet(of: join.after, in: url, before: false) }
            // A side with no quiet takes the other's room; with none on either, the cut keeps its dip.
            guard let quietA = heardA ?? heardB, let quietB = heardB ?? heardA else { continue }
            let toneA = RoomTone.make(from: quietA, count: count, rate: rate, seed: UInt64(join.index))
            let toneB = RoomTone.make(from: quietB, count: count, rate: rate, seed: UInt64(join.index) &+ 7_919)
            var piece = [Float](repeating: 0, count: count)
            for index in 0..<count {
                // The side's own sound ramps linearly through the dip; the room fills the power it leaves.
                let side = index < half ? 1 - Double(index) / Double(half) : Double(index - half) / Double(max(1, count - half))
                let fill = Float((max(0, 1 - side * side)).squareRoot())
                let across = Double(index) / Double(max(1, count - 1)) * .pi / 2
                let room = toneA[index] * join.before.volume * Float(cos(across)) + toneB[index] * join.after.volume * Float(sin(across))
                piece[index] = room * fill
            }
            pieces.append(Piece(start: Double(samples.count) / rate, duration: Double(count) / rate, at: join.time - dip))
            samples += piece
            // A little silence between pieces, so one never bleeds into the next.
            samples += [Float](repeating: 0, count: Int(0.01 * rate))
        }
        guard !pieces.isEmpty, let url = write(samples) else { return nil }
        return RoomToneTrack(url: url, pieces: pieces)
    }

    /// The quiet of one side: the pause Clean up heard (`RoomTonePlan.Side.quiet`), else the quietest 0.2 s of the sound within
    /// `RoomTonePlan.searched` of the cut on that side (`RoomTonePlan.quietest`). Nil when there is none.
    private static func quiet(of side: RoomTonePlan.Side, in url: URL, before: Bool) async -> [Float]? {
        if let heard = side.quiet { return await read(url, heard) }
        let span = before
            ? TimeSpan(start: max(0, side.edge - RoomTonePlan.searched), end: side.edge)
            : TimeSpan(start: side.edge, end: side.edge + RoomTonePlan.searched)
        guard let sound = await read(url, span) else { return nil }
        let step = Int(0.01 * rate)
        let levels = stride(from: 0, to: sound.count - step + 1, by: step).map { start in
            (sound[start..<(start + step)].reduce(0) { $0 + $1 * $1 } / Float(step)).squareRoot()
        }
        let window = Int(RoomTonePlan.shortestQuiet / 0.01)
        guard let start = RoomTonePlan.quietest(in: levels, window: window) else { return nil }
        return Array(sound[(start * step)..<min(sound.count, (start + window) * step)])
    }

    /// The first channel of `url`'s sound over `span` (seconds), at `rate`; nil when it has none.
    private static func read(_ url: URL, _ span: TimeSpan) async -> [Float]? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first, let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false,
        ])
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: span.start, preferredTimescale: 44_100), duration: CMTime(seconds: span.duration, preferredTimescale: 44_100)
        )
        let provider = reader.outputProvider(for: output)
        guard (try? reader.start()) != nil else { return nil }
        var samples: [Float] = []
        do {
            while let ready = try await provider.next() {
                ready.withUnsafeSampleBuffer { sample in
                    guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
                    let length = CMBlockBufferGetDataLength(block)
                    var chunk = [Float](repeating: 0, count: length / MemoryLayout<Float>.size)
                    chunk.withUnsafeMutableBytes { bytes in
                        if let base = bytes.baseAddress { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: base) }
                    }
                    samples += chunk
                }
            }
        } catch {
            return nil
        }
        return samples.count > Int(RoomTone.grain * rate) * 2 ? samples : nil
    }

    private static func write(_ samples: [Float]) -> URL? {
        let url = URL.temporaryDirectory.appending(path: "Cue-room-\(UUID().uuidString.prefix(8)).caf")
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: samples.count) }
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        } catch {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return url
    }
}
