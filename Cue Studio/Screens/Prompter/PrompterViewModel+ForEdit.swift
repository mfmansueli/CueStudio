//
//  PrompterViewModel+ForEdit.swift
//  Cue Studio
//

import Foundation

/// The recorder over the editor, for one more clip of the video being edited (owner, 16/12/2026; the timeline's "+" › Camera): the same
/// camera, teleprompter and script, in the edited take's own format. Its take is filed in Takes and goes into the edit
/// (`RecorderForEdit`). It is one part of a video, so nothing asks for a network's length, its recommended setup or the best take.
extension PrompterViewModel {
    var recordsForEdit: Bool { editedTakeID != nil }

    /// The clip matches the video it joins: its frame, resolution and frame rate, for this session only.
    func matchEditedTake() {
        guard let take = takes.take(id: editedTakeID) else { return }
        var camera = session.camera
        camera.aspect = take.aspect
        camera.resolution = take.resolution
        camera.frameRate = take.frameRate
        session.camera = camera
    }

    /// The recorder that was open over this one's editor is gone: the devices speak to this one again, and what was set there in Aa is how
    /// this one reads too, unless it left as well (closing both at once, the inner one finishes last, when another recorder may already
    /// be open).
    func takeDevicesBack() {
        guard !hasLeft else { return }
        if !isPractice { session.followRemembered(includingScrollMode: !sessionChoseScrollMode) }
        attachDevices()
    }

    /// The Remote, the Apple Watch and a take that ends by itself speak to this recorder.
    func attachDevices() {
        remote.attach(
            onCommand: { [weak self] command in self?.handle(command) },
            status: { [weak self] in self?.remoteStatus ?? .idle }
        )
        camera.onRecordingEnded = { [weak self] clip, reason in self?.recordingEndedByItself(clip, reason: reason) }
        attachWatch()
    }
}
