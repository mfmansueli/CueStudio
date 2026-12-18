//
//  AudioFileAnalyzerInput.swift
//  Cue Studio
//

import AVFoundation
import Speech

/// A sound file handed to a `SpeechAnalyzer` a piece at a time, read the way the rest of the app reads one
/// (`AVAudioFile.readNext`): a file that says it is longer than the sound it holds ends where its sound ends.
///
/// `SpeechAnalyzer.analyzeSequence(from:)` reads up to the length the file states and ends the whole analysis with -39 (end of
/// file) when the sound stops before it, so the take got no captions at all. An m4a that AVAssetExportSession wrote from a
/// composition can state up to ~0.06 s more than it holds (measured 18/12/2026: 6 of 8 people's readings put in a video and their
/// sound taken out again, 250 to 1,020 frames short). Pieces are read as the analyzer asks for them, so a long take is never all
/// in memory.
nonisolated struct AudioFileAnalyzerInput: AsyncSequence, Sendable {
    typealias Element = AnalyzerInput

    let url: URL
    private let sampleRate: Double
    private let channels: AVAudioChannelCount
    private let commonFormat: AVAudioCommonFormat
    private let isInterleaved: Bool

    /// Reads `url` and hands it on in `format`, the one the analyzer was prepared for: always converted, since `AnalyzerInput` takes
    /// only the analyzer's own kind of sound (16-bit; a buffer of floats, what `AVAudioFile` reads, stops the app on iOS 27).
    init(url: URL, format: AVAudioFormat) {
        self.url = url
        sampleRate = format.sampleRate
        channels = format.channelCount
        commonFormat = format.commonFormat
        isInterleaved = format.isInterleaved
    }

    /// The format to prepare the analyzer for: the one `modules` take best, close to how `url` sounds. Nil when they can't run here.
    static func format(of url: URL, for modules: [any SpeechModule]) async throws -> AVAudioFormat? {
        let natural = try AVAudioFile(forReading: url).processingFormat
        return await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: modules, considering: natural)
    }

    func makeAsyncIterator() -> Iterator {
        Iterator(reader: Reader(
            url: url,
            format: AVAudioFormat(commonFormat: commonFormat, sampleRate: sampleRate, channels: channels, interleaved: isInterleaved)
        ))
    }

    struct Iterator: AsyncIteratorProtocol {
        fileprivate let reader: Reader

        mutating func next() async throws -> AnalyzerInput? {
            try reader.next().map { AnalyzerInput(buffer: $0) }
        }
    }

    /// Opens the file at the first piece asked for (a file that can't be opened throws there, as `analyzeSequence(from:)` did) and
    /// keeps one converter across the pieces, so the resampler's state runs on from one to the next.
    fileprivate final class Reader {
        /// Half a second of the file a read.
        private static let pieceLength = 0.5

        private let url: URL
        private let format: AVAudioFormat?
        private var file: AVAudioFile?
        private var converter: AVAudioConverter?
        private var piece: AVAudioPCMBuffer?
        private var isFinished = false

        init(url: URL, format: AVAudioFormat?) {
            self.url = url
            self.format = format
        }

        /// The next piece in the analyzer's format, a buffer of its own (the analyzer may still hold the one before); nil at the end.
        func next() throws -> AVAudioPCMBuffer? {
            guard !isFinished else { return nil }
            let file = try opened()
            guard let format else { throw CocoaError(.featureUnsupported) }
            let frames = AVAudioFrameCount(Swift.max(1, file.processingFormat.sampleRate * Self.pieceLength))
            return try converted(from: file, to: format, frames: frames)
        }

        private func opened() throws -> AVAudioFile {
            if let file { return file }
            let opened = try AVAudioFile(forReading: url)
            file = opened
            return opened
        }

        private func converted(from file: AVAudioFile, to format: AVAudioFormat, frames: AVAudioFrameCount) throws -> AVAudioPCMBuffer? {
            let source = file.processingFormat
            if converter == nil { converter = AVAudioConverter(from: source, to: format) }
            if piece == nil { piece = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames) }
            let capacity = AVAudioFrameCount((Double(frames) * format.sampleRate / Swift.max(1, source.sampleRate)).rounded(.up)) + 64
            guard let converter, let piece, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return finish() }
            // The converter asks for the file's sound until the output is full; at the file's end it is told the stream ended, so
            // the resampler gives back what it still holds instead of keeping it.
            var readError: (any Error)?
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                do {
                    if try file.readNext(into: piece) {
                        inputStatus.pointee = .haveData
                        return piece
                    }
                } catch {
                    readError = error
                }
                inputStatus.pointee = .endOfStream
                return nil
            }
            if let readError { throw readError }
            if status == .error { throw error ?? CocoaError(.fileReadUnknown) }
            if status == .endOfStream { isFinished = true }
            return output.frameLength > 0 ? output : finish()
        }

        private func finish() -> AVAudioPCMBuffer? {
            isFinished = true
            return nil
        }
    }
}
