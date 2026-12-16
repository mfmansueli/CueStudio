//
//  ClipsViewModel+Montage.swift
//  Cue Studio
//

import Foundation
import SwiftUI

/// Montage: copying a section, putting sections in another order, and adding other takes or
/// videos as sections of their own. The first time the edit is arranged, its texts, media and
/// voice-overs are pinned to the section they play on, so they travel with it; a copied section
/// gets copies of its own (new identities). Removing a section never touches the take or the video
/// it came from. Each change is one undo step.
extension ClipsViewModel {
    /// A section of the edit as the Clips sheet lists it.
    struct Clip: Identifiable, Equatable {
        let id: UUID
        let index: Int
        /// "This take", or the other take's or video's name.
        let title: String
        /// Edited seconds.
        let duration: TimeInterval
        let sourceID: UUID?
        /// Seconds of its recording shown on its thumbnail.
        let thumbnailTime: TimeInterval
        /// Its Rotate, Mirror and Crop: the thumbnail shows them.
        var orientation = ClipOrientation.identity
    }

    /// Every section, in play order.
    var clipList: [Clip] {
        let timeline = edit.timeline
        return timeline.segments.enumerated().map { index, segment in
            Clip(
                id: segment.id, index: index, title: title(ofSource: segment.sourceID), duration: segment.duration,
                sourceID: segment.sourceID, thumbnailTime: (segment.sourceStart + segment.sourceEnd) / 2,
                orientation: segment.orientation
            )
        }
    }

    // MARK: - Arranging

    /// Copies a section right after it, with what plays on it.
    func duplicateSection(_ id: UUID) {
        guard isReady else { return }
        var next = arranged(edit)
        // What starts on it as it plays (after a split, the right part's layers still name the left part).
        let on = next.layersStarting(onSegment: id)
        guard let copyID = next.timeline.duplicateSegment(id: id) else { return }
        next.texts += on.texts.map { index in
            var copy = next.texts[index]
            copy.id = UUID()
            copy.clipAnchor?.segmentID = copyID
            return copy
        }
        next.media += on.media.map { index in
            var copy = next.media[index]
            copy.id = UUID()
            copy.clipAnchor?.segmentID = copyID
            return copy
        }
        next.voiceOvers += on.voiceOvers.map { index in
            var copy = next.voiceOvers[index]
            copy.id = UUID()
            copy.clipAnchor?.segmentID = copyID
            return copy
        }
        commit(EditSnapshot(next))
        toast.show(String(localized: "Section copied"))
    }

    /// Moves the section at `source` so it plays at `destination`.
    func moveSection(from source: Int, to destination: Int) {
        guard isReady else { return }
        var next = arranged(edit)
        guard next.timeline.moveSegment(from: source, to: destination) else { return }
        commit(EditSnapshot(next))
    }

    // MARK: - Adding

    /// The creator's other takes, newest first: Add photo or video › Insert as clip offers them before Photos.
    var addableTakes: [Take] {
        takes.takes.filter { $0.id != take.id }
    }

    /// Adds another take from the library at the playhead (`addSource`).
    func addClip(from take: Take) async {
        guard isReady else { return }
        let file = takes.videoURL(for: take)
        do {
            let duration = try await editing.sourceDuration(ofVideoAt: file)
            guard !isClosed else { return }
            let name = try EditMediaFiles.link(file)
            importedFiles.insert(name)
            let title = String(localized: "\(take.scriptTitle) · Take \(take.number)")
            var source = ClipSource(fileName: name, duration: duration, title: title, takeID: take.id)
            source.scriptReference = take.captionScript(current: library.script(id: take.scriptID))
            // The background it was recorded with comes along, so it plays here as it does on its own; its photo as one of this
            // edit's, which stays if that take is deleted.
            var background = take.edit?.backgroundSettings(of: nil) ?? BackgroundEffect()
            if let photo = background.imageFileName, let own = try? EditMediaFiles.link(EditMediaFiles.url(for: photo)) {
                importedFiles.insert(own)
                background.imageFileName = own
            }
            addSource(source, background: background)
        } catch {
            noteFailure(error, "addTake")
            toast.show(String(localized: "Can't add this take"), kind: .problem)
        }
    }

    /// A video picked in Files, copied into the edit's media; nil when it can't be (said) or Cancel stopped it.
    func importVideoFile(at url: URL) async -> ImportedMedia? {
        guard isReady, !isImportingMedia else { return nil }
        isImportingMedia = true
        defer { isImportingMedia = false }
        do {
            let video = try await session.importVideo(from: url)
            importedFiles.insert(video.fileName)
            return video
        } catch is CancellationError {
            return nil
        } catch {
            noteFailure(error, "importVideoFile")
            toast.show(EditorErrorMessage.text(for: error, otherwise: String(localized: "Can't add this file")), kind: .problem)
            return nil
        }
    }

    /// Adds a video from Photos to the sequence (`addSource`), from the part picked (`pick`).
    func addClip(_ pick: MediaPick) {
        guard isReady, !isClosed else { return }
        importedFiles.insert(pick.imported.fileName)
        guard pick.imported.kind == .video, let duration = pick.imported.duration else {
            toast.show(String(localized: "Pick a video first"), kind: .problem)
            return
        }
        let part = TimeSpan(start: pick.start, end: min(duration, pick.start + pick.wanted))
        addSource(ClipSource(fileName: pick.imported.fileName, duration: duration, title: String(localized: "Video")), part: part)
    }

    /// Where a clip added to the sequence goes: between two clips, never inside one (to put something in the middle of a clip, Split
    /// it first). At the cut nearest the playhead, as in Instagram's Edits and iMovie (owner, 16/12/2026); with the clip under the
    /// playhead picked, right after it, so clips added one after the other stay in the order they came (each new one is picked).
    /// `index` is its place among the clips once it's in, `time` where it starts.
    var sequenceInsertion: (index: Int, time: TimeInterval) {
        let timeline = edit.timeline
        let time = min(max(0, player.currentTime), timeline.editedDuration)
        let picked = timeline.segments.firstIndex { segment in
            guard selection == .clip(segment.id), let index = timeline.index(ofSegment: segment.id) else { return false }
            let start = timeline.editedStart(ofSegmentAt: index)
            return time > start - EditTimeline.minimumDuration && time < start + segment.duration + EditTimeline.minimumDuration
        }
        let index = picked ?? timeline.segmentIndex(atEdited: time)
        let start = timeline.editedStart(ofSegmentAt: index)
        let length = timeline.segments[index].duration
        return picked == nil && time - start < length / 2 ? (index, start) : (index + 1, start + length)
    }

    /// "Goes in at 00:12.4, before clip 3": where an added clip will start, under the choice.
    var insertionNote: String {
        let place = sequenceInsertion
        let at = DurationText.editor(place.time)
        if place.index >= edit.timeline.segments.count { return String(localized: "Goes in at the end, at \(at)") }
        return String(localized: "Goes in at \(at), before clip \(place.index + 1)")
    }

    /// The new clip goes where `sequenceInsertion` says (playing `part` of its recording, the whole of it by default, over
    /// `background`), is picked (its tools and outline show where it went) and the playhead moves to its start; the toast says
    /// how much longer the video got.
    private func addSource(_ source: ClipSource, part: TimeSpan? = nil, background: BackgroundEffect = BackgroundEffect()) {
        let place = sequenceInsertion
        var next = arranged(edit)
        guard let id = next.timeline.insertClip(source: source.id, duration: source.duration, span: part, at: place.index) else {
            toast.show(String(localized: "Video too short to add"), kind: .problem)
            return
        }
        next.sources.append(source)
        next.setBackground(background, for: source.id)
        let before = edit
        commit(EditSnapshot(next))
        let index = next.timeline.index(ofSegment: id) ?? 0
        let start = next.timeline.editedStart(ofSegmentAt: index)
        let longer = next.timeline.segments[index].duration
        player.seek(to: start)
        selection = .clip(id)
        let added = String(
            localized: "\(source.title) added as clip \(index + 1), at \(DurationText.editor(start)) · the video is \(DurationText.tenths(longer)) longer"
        )
        // Music stays where it is in the edit (now under the new clip); the toast offers to move what starts from here along.
        guard !MusicClip.music(startingFrom: start, in: before.music, duration: before.editedDuration).isEmpty else {
            sayUndoable(added)
            return
        }
        let timeline = edit.timeline
        toast.show(
            String(inInterfaceLanguage: Self.musicStaysMessage(clip: index + 1)),
            action: ToastAction(title: String(localized: "Move music along")) { [weak self] in
                self?.moveMusicAlong(from: start, by: longer, ifStill: timeline)
            }
        )
    }

    /// The toast's words when the new clip went in before music, beside Move music along: only the clip it became, so they fit the
    /// two lines a toast with a button has, in every language on an SE (`ClipInsertToastFitTests`). The whole sentence (its name,
    /// where it went, how much longer the video got, and that the music stayed) was cut after its first words; the button says the
    /// rest. A resource, so the test reads it in each language: `String(localized:bundle:)` would leave the interface language out.
    static func musicStaysMessage(clip: Int) -> LocalizedStringResource {
        LocalizedStringResource(
            "Clip \(clip) added",
            comment: "Toast after a clip is inserted before the music, beside the Move music along button (the music stayed where it was)"
        )
    }

    /// The music that starts at `time` or later plays `seconds` later (along with the clip put in there), as one undo step; not
    /// when the video changed since.
    func moveMusicAlong(from time: TimeInterval, by seconds: TimeInterval, ifStill timeline: EditTimeline) {
        guard edit.timeline == timeline else {
            toast.show(String(localized: "The video changed meanwhile · Move the music on its track"), kind: .problem)
            return
        }
        let duration = edit.editedDuration - seconds
        change { $0.music = MusicClip.moved($0.music ?? [], startingFrom: time, in: duration, by: seconds) }
        sayUndoable(String(localized: "Music moved along"))
    }

    /// Reorder: the clips in a list to drag, from the clip's tools or holding a clip on the timeline. One clip: nothing to order.
    /// The picked clip's Transition (its bar): the cut after it, or, on the last clip, the one before it, picked with its panel
    /// open (a picked clip's own cuts give their marks to its handles). A video of one clip has no cut, and says how to make one.
    func openClipTransition() {
        let segments = edit.timeline.segments
        guard segments.count > 1, let clip = targetClip, let index = segments.firstIndex(where: { $0.id == clip.id }) else {
            toast.show(String(localized: "Split or add a clip to add a transition"), kind: .problem)
            return
        }
        player.pause()
        selection = .join(segments[min(index + 1, segments.count - 1)].id)
    }

    func openClipOrder() {
        guard isReady else { return }
        guard edit.timeline.segments.count > 1 else {
            toast.show(String(localized: "Split or add a clip to reorder"), kind: .problem)
            return
        }
        player.pause()
        sheet = .clipOrder
    }

    // MARK: - Freeze frame

    /// How long a freeze frame holds at first; its file is longer, so its end handle can stretch it.
    static let freezeLength: TimeInterval = 2
    static let freezeFileLength: TimeInterval = 5

    /// Holds the frame under the playhead: the clip is split there and the frame plays as a clip of its own, silent, with the
    /// look of the clip it came from (the music and voice-overs keep going), and is picked, its end handle ready to hold it
    /// longer. One undo step; the recording is never touched. A picked clip needs the playhead on it, as Split does: never a
    /// frame of another clip.
    func freezeFrame() async {
        guard isReady, !isImportingMedia else { return }
        let time = player.currentTime
        let timeline = edit.timeline
        let index = timeline.segmentIndex(atEdited: time)
        if let id = selection?.clipID, timeline.index(ofSegment: id) != index {
            toast.show(String(localized: "Move playhead onto the clip"), kind: .problem)
            return
        }
        let segment = timeline.segments[index]
        let url = segment.sourceID.flatMap { clipSourceURLs[$0] } ?? videoURL
        isImportingMedia = true
        defer { isImportingMedia = false }
        player.pause()
        // The ring turns until the frozen frame (or why not) takes its place; a frame that can't go in lets it go.
        let work = toast.showWorking(String(localized: "Freezing the frame…"))
        defer { toast.endWorking(work) }
        let name: String
        do {
            name = try await editing.stillClip(ofVideoAt: url, at: timeline.sourceTime(forEdited: time), length: Self.freezeFileLength)
        } catch is CancellationError {
            // The editor closed meanwhile: nothing to say.
            return
        } catch {
            noteFailure(error, "freezeFrame")
            toast.show(String(localized: "Can't freeze this frame"), kind: .problem, ending: work)
            return
        }
        guard !isClosed else {
            EditMediaFiles.remove([name])
            return
        }
        // The frame took a moment (about 2 s in 4K): if the cuts changed meanwhile, the place it was for may be gone.
        guard edit.timeline == timeline else {
            EditMediaFiles.remove([name])
            toast.show(String(localized: "The video changed meanwhile · Freeze the frame again"), kind: .problem, ending: work)
            return
        }
        importedFiles.insert(name)
        var next = arranged(edit)
        let at: Int
        if next.timeline.split(atEdited: time) {
            at = index + 1
        } else {
            // Too close to an edge to split: before the clip near its start, after it near its end.
            let start = timeline.editedStart(ofSegmentAt: index)
            at = time - start < segment.duration / 2 ? index : index + 1
        }
        // The clip's look, and the background its recording plays with (the frozen frame is a recording of its own).
        var look = segment.look ?? ClipLook()
        if look.background == nil, let background = edit.background(for: segment) { look.background = background }
        var source = ClipSource(fileName: name, duration: Self.freezeFileLength, title: String(localized: "Freeze frame"))
        // Where the frame came from (through a reversed or frozen clip, the recording it shows), so a Blur area on that moment
        // hides it on the still too.
        let frozenAt = timeline.sourceTime(forEdited: time)
        let shown = segment.sourceID.flatMap { id in edit.sources.first { $0.id == id } }
        if let reversal = shown?.reversal {
            source.still = FrameOrigin(sourceID: reversal.sourceID, time: reversal.span.end - frozenAt)
        } else if let still = shown?.still {
            source.still = still
        } else {
            source.still = FrameOrigin(sourceID: segment.sourceID, time: frozenAt)
        }
        guard let id = next.timeline.insertClip(
            source: source.id, duration: source.duration, span: TimeSpan(start: 0, end: Self.freezeLength), at: at,
            look: look.isEmpty ? nil : look
        ), let inserted = next.timeline.index(ofSegment: id) else { return }
        // Turned, mirrored and cropped as the clip shows it (the still is of the recording's upright frame, as the clip's is).
        var frozen = next.timeline.segments[inserted]
        frozen.quarterTurns = segment.quarterTurns
        frozen.isMirrored = segment.isMirrored
        frozen.crop = segment.crop
        next.timeline.replaceSegment(frozen)
        next.sources.append(source)
        commit(EditSnapshot(next))
        player.seek(to: next.timeline.editedStart(ofSegmentAt: inserted))
        // Picked, so its end handle is there to drag, as the toast says.
        toolMenu = nil
        selection = .clip(id)
        toast.show(
            String(localized: "Frame frozen for \(Int(Self.freezeLength)) seconds · drag its end to hold longer"),
            action: undoAction, ending: work
        )
    }

    // MARK: - Private

    /// `edit` ready to be arranged: pinned to its sections the first time.
    func arranged(_ edit: TakeEdit) -> TakeEdit {
        var next = edit
        if !next.timeline.isArranged { next.anchorOverlays() }
        return next
    }

    private func title(ofSource id: UUID?) -> String {
        guard let id else { return String(localized: "This take") }
        return edit.sources.first { $0.id == id }?.title ?? String(localized: "Video")
    }
}
