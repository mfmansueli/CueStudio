//
//  ReadingWriter.swift
//  Cue StudioUITests
//

import AVFoundation

/// Writes what `AVSpeechSynthesizer.write` hands over, one buffer at a time on one queue, until the empty one that ends it.
final class ReadingWriter: @unchecked Sendable {
    var finished: (() -> Void)?
    private(set) var error: (any Error)?
    private let url: URL
    private var file: AVAudioFile?

    init(url: URL) {
        self.url = url
    }

    func take(_ buffer: AVAudioBuffer) {
        guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
            file = nil
            finished?()
            finished = nil
            return
        }
        do {
            let file = try file ?? AVAudioFile(
                forWriting: url, settings: buffer.format.settings, commonFormat: buffer.format.commonFormat, interleaved: buffer.format.isInterleaved
            )
            self.file = file
            try file.write(from: buffer)
        } catch {
            self.error = error
        }
    }
}
