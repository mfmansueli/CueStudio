//
//  TakeEditing.swift
//  Cue Studio
//

import AVFoundation
import Foundation

/// The media work behind Quick edit. Screens depend on this protocol so tests can use a fake.
protocol TakeEditing: AnyObject {
    /// Length of the recording, read from the file. Throws `EditSourceError` when the file is gone
    /// or can't be played.
    func sourceDuration(ofVideoAt url: URL) async throws -> TimeInterval
    /// Frames per second of the recording, read from the file; nil when it can't be read.
    func frameRate(ofVideoAt url: URL) async -> Double?
    /// Clean Up's findings: pauses from the take's loudness (the silence level following a loud background or a soft voice, and
    /// saying how sure it could be: `CleanUpFindings.pauseHearing`), and filler words and possible retakes from its transcript in
    /// `language` (pauses only when no speech model can listen), with the lines of `script` ("" for none) said more than once;
    /// and whether the words were heard, and in what language (`CleanUpFindings.hearing`). None for a take without sound. Throws
    /// when the sound can't be read.
    func cleanUpFindings(
        forVideoAt url: URL, language: SpeechLanguageRequest, spokenAmong candidates: [CueLanguage], script: String
    ) async throws -> CleanUpFindings
    /// Captions from what is said in the take, heard in `language`. The voice decides the words and
    /// when; `script` (empty for a take without one) only lends its spelling where it reliably
    /// matches. Nothing is ever spread over the take: without sound, speech or a model for the
    /// language, the outcome says so. With `spokenAmong` (a take without a script: the language it would be
    /// heard in first, then other likely ones), the first seconds are heard in each and the take is heard in
    /// the one spoken (`SpokenLanguageIdentifier`), or the outcome asks which it is (`.unknownLanguage`). Reports where it is through `progress`; throws
    /// `CancellationError` when the task is cancelled, and other errors when the sound can't be
    /// read.
    func captions(
        forVideoAt url: URL, script: String, language: SpeechLanguageRequest, spokenAmong candidates: [CueLanguage],
        progress: @escaping @Sendable (CaptionProgress) -> Void
    ) async throws -> CaptionOutcome
    /// The edited take for a player, prepared for `purpose` the way the export prepares it (`EditRenderRequest`).
    func previewItem(forVideoAt url: URL, edit: TakeEdit, purpose: EditRenderPurpose) async throws -> AVPlayerItem
    /// The loudest sample of `edit`'s sounds mixed together as an export mixes them, before its limiter (`Mixdown.peak`): over 1 the
    /// preview distorts where the exported file doesn't. Nil when the edit plays one sound (nothing is mixed).
    func mixPeak(forVideoAt url: URL, edit: TakeEdit) async throws -> Float?
    /// The volume at which the take's untreated sound is as loud as the Voice tool's result, for
    /// "Compare with original"; nil when the take has no speech to measure.
    func matchedOriginalVolume(forVideoAt url: URL, edit: TakeEdit) async -> Double?
    /// What Auto measured on a clip: a correction from a few frames of the stretches of the
    /// recording it plays (`spans`), analyzed on the device. The same clip gives the same
    /// correction. Nil when no frame can be read; throws `CancellationError` when cancelled.
    func autoCorrection(forVideoAt url: URL, spans: [TimeSpan]) async throws -> AutoCorrection?
    /// The cover drawn as a JPEG (a frame or photo, cropped to the take's frame, with its title);
    /// nil when its picture can't be read.
    func coverImage(_ cover: VideoCover, forVideoAt url: URL, edit: TakeEdit) async -> Data?
    /// Freeze frame: the frame at `time` of the recording at `url` as a silent video `length` seconds long, in the edit's
    /// media (`EditMediaFiles`). Returns its file name; throws when the frame can't be read or written.
    func stillClip(ofVideoAt url: URL, at time: TimeInterval, length: TimeInterval) async throws -> String
    /// Extract audio: a stretch of a recording's sound as an audio file of its own in the edit's media, at the clip's speed and
    /// as Studio Voice treats it (`SoundExtraction`). Throws `AudioTrackExtractor.ExtractError.noAudio` when it has no sound.
    func extractSound(_ request: SoundExtraction) async throws -> ExtractedSound
    /// The words heard in the recording at `url`, in `language`, with when each is said (the transcript Clean up and captions share,
    /// heard once); `script` lends its spelling. Nil when nothing could be heard.
    func spokenWords(ofVideoAt url: URL, language: SpeechLanguageRequest, script: String) async -> [CaptionWord]?

    /// Decides the export's cuts of `edit` ahead of it, in the background (`JoinPreparation`): the export then only draws.
    func prepareJoins(forVideoAt url: URL, edit: TakeEdit) async
}

extension TakeEditing {
    /// The edited take for a take's review: the edit as it is.
    func previewItem(forVideoAt url: URL, edit: TakeEdit) async throws -> AVPlayerItem {
        try await previewItem(forVideoAt: url, edit: edit, purpose: .reviewPreview)
    }
}
