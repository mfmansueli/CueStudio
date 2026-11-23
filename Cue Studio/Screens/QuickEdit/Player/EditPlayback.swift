//
//  EditPlayback.swift
//  Cue Studio
//

import AVFoundation
import Foundation

/// Quick edit's transport and clock. The screen reads the playhead from here, never from a copy
/// of its own; tests use a fake.
protocol EditPlayback: AnyObject {
    /// The player the preview draws.
    var avPlayer: AVPlayer { get }
    /// Edited seconds: where the playhead is.
    var currentTime: TimeInterval { get }
    var isPlaying: Bool { get }
    var state: EditPlaybackState { get }
    /// A rebuild is taking long enough to say so.
    var isProcessing: Bool { get }
    /// A part under review (edited seconds): "Remove part"'s red range. Playing from before its
    /// end stops exactly at its end instead of running on; from its end, it plays the part again.
    var reviewedPart: ClosedRange<TimeInterval>? { get set }
    /// Silent while a voice-over is recorded, so the take's sound doesn't leak into it.
    var isMuted: Bool { get set }
    /// A finger is shaping a speed curve or dragging a handle: curved clips' sound is stretched in steps (instant) instead of
    /// rendered along the curve; turned off, the edit is drawn again with the rendered sound.
    var stepsCurveSound: Bool { get set }
    /// A finger holds a timeline handle: the voice-overs and caption lines it moves wait for it to lift (`QuickEditPlayer`).
    var holdsHandle: Bool { get set }
    /// Told each time playing stops, whatever stopped it (Pause, the end of the video, a scrub, closing).
    var playingStopped: (@MainActor () -> Void)? { get set }

    /// Plays `edit` from now on, keeping the playhead on the same moment of the recording (or
    /// where the edit picks up, when that moment was cut).
    func show(_ edit: TakeEdit)
    /// Draws the edit shown again (something it reads besides the edit changed: a recording's motion analysis came in).
    func redraw()
    /// Draws the paused frame again because what the compositor reads at each frame changed (`PreviewMotionHold`), not the edit.
    func redrawPausedFrame()
    /// Builds the edit shown from scratch, after the preview failed (`state == .failed`): Try again, or Cue coming back to the
    /// front after iOS reset its media services.
    func retry()
    func play()
    func pause()
    func togglePlayback()
    /// Jumps exactly to `time` (edited seconds).
    func seek(to time: TimeInterval)
    /// Follows a finger: pauses, and keeps up with the latest time.
    func scrub(to time: TimeInterval)
    func endScrub()
    /// Stops for good, when Quick edit closes.
    func stop()
    /// `hold` gets the picture on screen right before the player swaps to an item with other pieces
    /// or tracks, to show until the new item has a picture of its own. Kept while `owner` lives.
    func addFrameHolder(_ owner: AnyObject, hold: @escaping @MainActor (CGImage) -> Void)
    /// The picture on screen now, for a new view of the video to show until it has its own (full screen growing out of the card).
    func frameOnScreen() -> CGImage?
}
