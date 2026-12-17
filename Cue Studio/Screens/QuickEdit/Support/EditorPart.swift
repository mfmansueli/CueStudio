//
//  EditorPart.swift
//  Cue Studio
//

import Foundation
import PhotosUI
import SwiftUI

/// A part of the editor with its own state (Captions, …): it reads and changes the edit, plays and picks through its session
/// (`EditorSession`), which it holds, with the same words the editor uses, so a tool's code reads the same wherever it lives.
@MainActor
protocol EditorPart: AnyObject {
    var session: EditorSession { get }
}

extension EditorPart {
    /// The recipe being edited. It changes only through the document: as an undo step (`changeEdit`, `change`, `commit`), by
    /// Undo and Redo, with what listening found (`updateFindings`), or with what Paste look remembers (`remember`).
    var edit: TakeEdit { session.document.edit }
    /// What undo keeps of the edit.
    var snapshot: EditSnapshot { session.document.snapshot }
    var player: EditPlayback { session.player }
    /// The take being edited, and its recording.
    var take: Take { session.take }
    var videoURL: URL { session.videoURL }
    var jobs: EditorJobs { session.jobs }
    var toast: ToastService { session.toast }
    var isReady: Bool { session.isReady }
    /// The editor closed: what a job hands back after is dropped.
    var isClosed: Bool { session.jobs.isClosed }

    var selection: EditorSelection? {
        get { session.selection }
        set { session.selection = newValue }
    }

    var panel: EditorPanel? {
        get { session.panel }
        set { session.panel = newValue }
    }

    var panelTab: EditorPanelTab {
        get { session.panelTab }
        set { session.panelTab = newValue }
    }

    var toolMenu: EditorToolMenu? {
        get { session.toolMenu }
        set { session.toolMenu = newValue }
    }

    var sheet: EditorSheet? {
        get { session.sheet }
        set { session.sheet = newValue }
    }

    /// The take's script as captions, Clean Up and the narration read it; nil for a freestyle take.
    var captionScript: Script? { session.captionScript }

    /// A file is being brought in or written: one at a time (`EditorSession.isImportingMedia`).
    var isImportingMedia: Bool {
        get { session.isImportingMedia }
        set { session.isImportingMedia = newValue }
    }

    /// Media files copied in while the editor is open (`EditorSession.importedFiles`).
    var importedFiles: Set<String> {
        get { session.importedFiles }
        set { session.importedFiles = newValue }
    }

    var undoAction: ToastAction { session.undoAction }

    func sayUndoable(_ message: String) {
        session.sayUndoable(message)
    }

    func announce(_ message: String) {
        session.announce(message)
    }

    func previewPart(_ range: ClosedRange<TimeInterval>, back: TimeInterval? = nil) {
        session.previewPart(range, back: back)
    }

    func noteFailure(_ error: any Error, _ operation: String) {
        session.noteFailure(error, operation)
    }

    /// Why the photo library is open, if it is (`EditorSession.photoRequest`).
    var photoRequest: PhotoRequest? {
        get { session.photoRequest }
        set { session.photoRequest = newValue }
    }

    /// A video picked to replace something, waiting for its part (`EditorSession.partChoice`).
    var partChoice: MediaPartChoice? {
        get { session.partChoice }
        set { session.partChoice = newValue }
    }

    /// Opens the photo library for `purpose`.
    func requestPhoto(_ purpose: PhotoRequest.Purpose) {
        photoRequest = PhotoRequest(purpose: purpose)
    }

    /// Frames per second of the recording (`EditorSession.frameRate`).
    var frameRate: Double { session.frameRate }

    /// A reverse or an import the creator waits for (`EditorSession.work`).
    var work: EditorWork? {
        get { session.work }
        set { session.work = newValue }
    }

    /// The picked photo or video copied in, with its progress over the preview.
    func importPicked(_ item: PhotosPickerItem) async throws -> ImportedMedia {
        try await session.importPicked(item)
    }

    func reportWork(_ job: EditorJobs.Kind, _ fraction: Double) {
        session.reportWork(job, fraction)
    }

    /// Cancel, on the pill: the work stops and the edit stays as it was.
    func cancelWork() {
        session.cancelWork()
    }

    // MARK: - Changing the edit (`EditDocument`)

    /// Texts, media, voice-overs, captions, the cover or the style changed as an undo step.
    func change(key: String? = nil, _ update: (inout EditSnapshot) -> Void) {
        session.document.change(key: key, update)
    }

    /// Anything the creator decides on the edit, changed as an undo step.
    func changeEdit(key: String? = nil, _ update: (inout TakeEdit) -> Void) {
        session.document.changeEdit(key: key, update)
    }

    /// Anything the creator decides, as one undo step with `taken` while that is still the last one (`EditDocument`).
    func changeEdit(finishing taken: (before: EditSnapshot, after: EditSnapshot)?, _ update: (inout TakeEdit) -> Void) {
        session.document.changeEdit(finishing: taken, update)
    }

    /// A new timeline (and decisions about suggestions) as an undo step.
    func commit(_ timeline: EditTimeline, suggestions: [CleanUpSuggestion]? = nil, key: String? = nil) {
        session.document.commit(timeline, suggestions: suggestions, key: key)
    }

    /// What undo keeps, changed as an undo step.
    func commit(_ next: EditSnapshot, key: String? = nil) {
        session.document.commit(next, key: key)
    }

    /// What listening found, laid on without an undo step.
    func updateFindings(_ update: (inout TakeEdit) -> Void) {
        session.document.updateFindings(update)
    }

    /// What Paste look remembers in the project, kept without an undo step.
    func remember(_ update: (inout TakeEdit) -> Void) {
        let before = RememberedLook(of: session.document.edit)
        session.document.remember(update)
        let after = RememberedLook(of: session.document.edit)
        if after != before { session.keepRememberedLook(after) }
    }

    /// A gesture on the timeline or the preview, or a sheet, starts changing something: all of it is one undo step.
    func beginChange() {
        session.document.beginChange(by: .gesture)
    }

    /// The gesture or sheet is over.
    func endChange() {
        session.document.endChange(by: .gesture)
    }

    /// A control of the open panel starts changing something (a slider, a strip, a handle on the preview drawn only while
    /// the panel is open): one undo step, which also ends when the panel goes away.
    func beginPanelChange() {
        session.document.beginChange(by: .panel)
    }

    /// The panel's control let go.
    func endPanelChange() {
        session.document.endChange(by: .panel)
    }

    /// Whatever is still changing ends here, as its own undo step: before Done, a narration, a step of its own.
    func endAllChanges() {
        session.document.endAllChanges()
    }
}
