//
//  PrompterViewModel+Display.swift
//  Cue Studio
//

import Foundation

/// What the screen reads from the prompter besides the scroll: the size of the words, the newest take and the monetization chip and
/// warning while a take records.
extension PrompterViewModel {
    /// Studio text is read from further away, so it is bigger.
    var fontSize: Double {
        let size = session.prompter.size
        return mode == .studio ? (size * PrompterSettings.studioScale).rounded() : session.prompter.heldToSelfie.size
    }

    var lineHeight: Double { fontSize * session.prompter.lineSpacing }

    /// The script's paragraphs. The text view asks every frame while the text plays, so they are kept (`paragraphCache`) until the script's
    /// text changes: parsing a long script 60 to 120 times a second kept the main thread busy for nothing (17/12/2026, the freeze's samples).
    var paragraphs: [String] {
        let text = script?.text ?? ""
        if let paragraphCache, paragraphCache.text == text { return paragraphCache.paragraphs }
        let paragraphs = CueParser.paragraphs(in: text)
        paragraphCache = (text, paragraphs)
        return paragraphs
    }

    /// Newest take of the video being recorded (this script, this network; `recordingVideo`), or of the freestyle recordings.
    /// None over the editor: a review there would open another editor.
    var lastTake: Take? {
        guard !recordsForEdit else { return nil }
        guard let video = recordingVideo else { return takes.takes.first(where: \.isFreestyle) }
        return takes.takes.first { $0.videoKey == video }
    }

    /// How many takes the video being recorded has (the freestyle recordings, in Freestyle): the last take's badge.
    var lastTakeCount: Int {
        guard !recordsForEdit else { return 0 }
        guard let video = recordingVideo else { return takes.takes.count(where: \.isFreestyle) }
        return takes.takes(in: video).count
    }

    var monetizationChip: String? {
        guard isRecording, hasScript else { return nil }
        return MonetizationCheck.chipLabel(elapsed: TimeInterval(recordingSeconds), preset: lengthGoal)
    }

    /// The network's length to reach, which is the whole video's: none for a take that started inside the script.
    var lengthGoal: PlatformPreset? { takeIsAPart ? nil : preset }

    var stopWarningTitle: String? {
        MonetizationCheck.warningTitle(elapsed: TimeInterval(recordingSeconds), preset: lengthGoal)
    }

    var stopWarningMessage: String? { lengthGoal?.goal?.stopWarning }

    /// "About 9 min left in 4K" over the Selfie controls while the iPhone has little room left, before a take (`RecordingRoom`).
    var storageNotice: String? {
        guard mode == .selfie, !isPractice, !isRecording, reviewingTake == nil else { return nil }
        let camera = session.camera
        return RecordingRoom.notice(available: freeBytes, resolution: camera.resolution, frameRate: camera.frameRate, codec: camera.codec)
    }
}
