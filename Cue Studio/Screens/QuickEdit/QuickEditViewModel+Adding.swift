//
//  QuickEditViewModel+Adding.swift
//  Cue Studio
//

import Foundation

/// The timeline's "+" (`TimelineAddSource`): one more clip at the playhead, recorded now or picked.
extension QuickEditViewModel {
    /// What "+" offers now; nothing while there is nothing to add to (the video opening, a voice-over recording, Pauses marking its pauses).
    var addSources: [TimelineAddSource] {
        guard isReady, !audio.isRecordingVoiceOver, panel != .pauses else { return [] }
        return TimelineAddSource.allCases.filter { $0 != .takes || !clips.addableTakes.isEmpty }
    }

    func addClip(from source: TimelineAddSource) {
        guard addSources.contains(source) else { return }
        player.pause()
        toolMenu = nil
        switch source {
        case .camera:
            let launch = PrompterLaunch(scriptID: take.scriptID, mode: .selfie, platform: take.platform, editedTakeID: take.id)
            // The one just closed is still letting go of the camera: it would stop this one's.
            if clips.recorderHoldsCamera { clips.nextRecorder = launch } else { clips.recorder = launch }
        case .photos: openAddMedia(on: .photos)
        case .takes: openAddMedia(on: .takes)
        case .files: clips.picksVideoFile = true
        }
    }

    /// The clip recorded over the editor, already in Takes: in it goes at the playhead.
    func addRecorded(_ new: Take) async {
        clips.recorder = nil
        await clips.addClip(from: new)
    }

    /// The recorder over the editor let go of the camera and the Remote.
    func recorderGone() {
        clips.recorderHoldsCamera = false
        guard let next = clips.nextRecorder else { return }
        clips.nextRecorder = nil
        if !isClosed { clips.recorder = next }
    }

    /// A video picked in Files, copied in: which part of it comes next, as for one from Photos. It takes its turn after what is already
    /// being brought in or written, and never lands on something the creator opened while it downloaded.
    func addVideoFile(at url: URL) async {
        guard await waits(until: { !self.clips.isImportingMedia }), let video = await clips.importVideoFile(at: url) else { return }
        // Files may still be closing.
        try? await Task.sleep(for: .milliseconds(400))
        guard await waits(until: { self.sheet == nil && self.addSources.contains(.files) }) else { return }
        openAddMedia(on: .picked(MediaPick(video)))
    }

    /// False when the editor closed first.
    private func waits(until isFree: () -> Bool) async -> Bool {
        while !isClosed, !Task.isCancelled {
            if isFree() { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    private func openAddMedia(on opening: MediaSheetOpening) {
        overlays.mediaInsertMode = .sequence
        overlays.mediaSheetOpening = opening
        sheet = .media
    }
}
