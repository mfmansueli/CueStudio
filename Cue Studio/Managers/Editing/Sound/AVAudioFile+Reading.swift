//
//  AVAudioFile+Reading.swift
//  Cue Studio
//

import AVFoundation

nonisolated extension AVAudioFile {
    /// The next `frameCount` frames (as many as `buffer` holds when nil) into `buffer`; false once the sound is over.
    ///
    /// Some videos say their sound lasts a moment longer than it does: the last packet isn't there (converters and editing apps that
    /// resample the sound write them; up to 1,150 frames short in files FFmpeg made). Reading on throws "end of file" where the sound
    /// really ends, and everything read before it is good, so it ends there too, never as a file that can't be read.
    func readNext(into buffer: AVAudioPCMBuffer, frameCount: AVAudioFrameCount? = nil) throws -> Bool {
        guard framePosition < length else { return false }
        do {
            try read(into: buffer, frameCount: frameCount ?? buffer.frameCapacity)
        } catch let error as NSError where error.domain == NSOSStatusErrorDomain && error.code == Self.endOfFile {
            return false
        }
        return buffer.frameLength > 0
    }

    /// `eofErr`, which the iOS SDK doesn't name.
    private static var endOfFile: Int { -39 }
}
