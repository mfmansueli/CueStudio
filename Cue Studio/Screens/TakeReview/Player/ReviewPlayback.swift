//
//  ReviewPlayback.swift
//  Cue Studio
//

import AVFoundation
import Foundation

/// The review's player: the take opens paused, a tap plays or pauses it, the scrubber seeks it, and the screen reads where
/// it is. Before you edit's preview of a part's take plays it too, only the stretch that goes in the video (`load(_:within:)`).
@MainActor
@Observable
final class ReviewPlayback {
    /// Playing, or about to (the audio session is getting ready).
    private(set) var isPlaying = false
    /// How much of the take has played, 0...1.
    private(set) var progress: Double = 0
    @ObservationIgnored let player = AVPlayer()
    @ObservationIgnored private let audioSession: PlaybackAudioSession
    /// Readies the audio session, then plays; anything that stops playback cancels it.
    @ObservationIgnored private var startTask: Task<Void, Never>?
    /// Where it plays from, and goes back to once it has played to the end: the take's start, or its stretch's (`load(_:within:)`).
    @ObservationIgnored private var start = CMTime.zero

    init(audioSession: PlaybackAudioSession = PlaybackAudioManager()) {
        self.audioSession = audioSession
        // Never sent to an AirPlay receiver as video: that doesn't mark the scene as captured, so nothing would hide it.
        // The sound still follows the audio route.
        player.allowsExternalPlayback = false
    }

    /// Shows `item` from its start, paused.
    func load(_ item: AVPlayerItem) {
        pause()
        start = .zero
        player.replaceCurrentItem(with: item)
        progress = 0
    }

    /// Shows only `span` of `item`, from its start, paused: it stops at the span's end, and `progress` is of the span. Returns once the
    /// player is there, so playing never shows a frame from before it.
    func load(_ item: AVPlayerItem, within span: TimeSpan) async {
        item.forwardPlaybackEndTime = CMTime(seconds: span.end, preferredTimescale: 600)
        load(item)
        guard span.start > 0 else { return }
        start = CMTime(seconds: span.start, preferredTimescale: 600)
        await player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func play() {
        startTask?.cancel()
        isPlaying = true
        startTask = Task { [weak self, audioSession] in
            await audioSession.prepareForPlayback()
            // Paused or left while the audio session got ready.
            guard !Task.isCancelled, let self else { return }
            self.startTask = nil
            self.player.play()
        }
    }

    func pause() {
        startTask?.cancel()
        startTask = nil
        player.pause()
        isPlaying = false
    }

    /// Jumps to `fraction` of a take `duration` seconds long, or of the stretch of it that plays (`load(_:within:)`).
    func seek(to fraction: Double, of duration: TimeInterval) {
        progress = fraction
        player.seek(
            to: start + CMTime(seconds: duration * fraction, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero
        )
    }

    /// Follows the player until the task is cancelled: the progress, whether it plays, and back to the start once it has played
    /// to the end. `duration`: how long what plays is, from where it starts.
    func follow(duration: () -> TimeInterval) async {
        while !Task.isCancelled {
            let length = duration()
            let seconds = (player.currentTime() - start).seconds
            let played = length > 0 && seconds.isFinite ? min(1, max(0, seconds / length)) : 0
            if played != progress { progress = played }
            // Only when it changes: every write tells the review, which reads it, to draw itself again.
            let playing = startTask != nil || player.timeControlStatus != .paused
            if playing != isPlaying { isPlaying = playing }
            if progress >= 0.999 && !isPlaying {
                await player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
                progress = 0
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
