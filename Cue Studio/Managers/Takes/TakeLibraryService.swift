//
//  TakeLibraryService.swift
//  Cue Studio
//

import CoreGraphics
import Foundation
import os

/// Recorded takes. Each take remembers the script version it was read from.
@MainActor
@Observable
final class TakeLibraryService {
    /// Newest first.
    private(set) var takes: [Take] = []

    /// Told about each take recorded (Cue learns from a draft the creator made their own, `DraftLearningService`).
    @ObservationIgnored var onTakeAdded: ((Take) -> Void)?

    private let repository: TakeRepository
    /// Quick edit's drafts: a deleted take's draft, and what only the draft named, go with it.
    private let drafts: QuickEditDraftStoring?
    private let now: () -> Date
    private let logger = Logger(subsystem: "studio.cue", category: "TakeLibrary")
    /// False when the library on disk couldn't be read: writing would replace it with what's in memory.
    @ObservationIgnored private var canSave = true
    /// Takes deleted whose Undo may still be on screen: their videos wait here (`awaitPurge`) until it is out of reach.
    @ObservationIgnored private var awaiting: [UUID: RemovedTake] = [:]
    /// Deletions written down before they run, so one iOS cuts short finishes at the next launch (`TakeOrphanSweep`).
    private let pendingDeletions: PendingTakeDeletions?
    /// A take is gone for good (deleted, or its Undo out of reach): what other services keep for it goes too (its exported files, a share
    /// queue left halfway). Set once by `AppServices`.
    @ObservationIgnored var takeGone: ((Take) -> Void)?
    /// The last write failed (the iPhone full): what changed is only in memory until a save works, the next change's or
    /// `saveAgainIfFailed` when Cue comes back to the front. The app says so (`RootView`).
    private(set) var saveFailed = false

    init(
        repository: TakeRepository = LocalTakeRepository(), drafts: QuickEditDraftStoring? = nil, pendingDeletions: PendingTakeDeletions? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.repository = repository
        self.drafts = drafts
        self.pendingDeletions = pendingDeletions
        self.now = now
    }

    /// The library on disk was read: until it is, nothing may look nameless (`TakeOrphanSweep`).
    var isRead: Bool { canSave }

    /// The videos of deleted takes whose Undo may still bring them back.
    var videosAwaitingPurge: Set<String> { Set(awaiting.values.map(\.take.fileName)) }

    func load() {
        do {
            takes = try repository.loadTakes().sorted { $0.recordedAt > $1.recordedAt }
            canSave = true
        } catch {
            // The library is there but couldn't be read (say, before the first unlock): saving now would write an empty
            // library over it. Nothing is saved until it is read (`reloadIfUnread`).
            canSave = false
            logger.error("Could not load takes: \(error.localizedDescription)")
        }
    }

    /// The library couldn't be read at launch (Cue woke in the background before the first unlock): read it again now,
    /// keeping the takes recorded since, so nothing made meanwhile is lost and saving can go on.
    func reloadIfUnread() {
        guard !canSave, let saved = try? repository.loadTakes() else { return }
        let made = Set(takes.map(\.id))
        takes = (takes + saved.filter { !made.contains($0.id) }).sorted { $0.recordedAt > $1.recordedAt }
        canSave = true
        logger.notice("Takes read after all: \(saved.count) on disk, \(made.count) made meanwhile")
    }

    // MARK: - Reading

    func take(id: UUID?) -> Take? {
        guard let id else { return nil }
        return takes.first { $0.id == id }
    }

    /// Every take of a script, whatever network it was recorded for (its page, its versions), newest first.
    func takes(for scriptID: UUID) -> [Take] {
        takes.filter { $0.scriptID == scriptID }
    }

    /// The takes of one video (`TakeVideoKey`), newest first.
    func takes(in video: TakeVideoKey) -> [Take] {
        video.takes(in: takes)
    }

    /// The take and the others of its video (same script, same network), by number, for the review strip. A
    /// freestyle take stands alone.
    func siblings(of take: Take) -> [Take] {
        let video = takes(in: take.videoKey)
        return (video.isEmpty ? [take] : video).sorted { $0.number < $1.number }
    }

    func count(for scriptID: UUID) -> Int {
        takes.reduce(0) { $0 + ($1.scriptID == scriptID ? 1 : 0) }
    }

    /// The script's videos (`TakeVideoKey`): the cards Takes shows for it.
    func videoCount(for scriptID: UUID) -> Int {
        TakeVideoKey.count(in: takes(for: scriptID))
    }

    /// The space these takes' recordings give back once deleted, from their files: none for one an edit also plays (a hard link, which stays).
    func recordedBytes(of takes: [Take]) -> Int64 {
        takes.reduce(0) { total, take in
            let file = try? videoURL(for: take).resourceValues(forKeys: [.fileSizeKey, .linkCountKey])
            guard let size = file?.fileSize, (file?.linkCount ?? 1) < 2 else { return total }
            return total + Int64(size)
        }
    }

    func videoURL(for take: Take) -> URL {
        repository.videoURL(named: take.fileName)
    }

    /// Take numbers keep counting per script, across its networks, so "Take 4" names one take of the script (freestyle recordings share
    /// one counter).
    func nextNumber(for scriptID: UUID?) -> Int {
        (takes.filter { $0.scriptID == scriptID }.map(\.number).max() ?? 0) + 1
    }

    // MARK: - Actions

    /// Moves the recording into the library and records its metadata: the format the camera really recorded in (`delivered`), else the
    /// one asked for. A background effect chosen
    /// while recording becomes the take's recipe (the recording keeps the camera's own image). When the library can't be
    /// written (the iPhone full), the take isn't added and its video goes back where the camera left it, where
    /// `TakeRecovery` finds it at the next launch: never a video in the library that no take points to.
    /// - Parameter platform: the network the recording was made for (the recorder's, which the creator may have changed for this session);
    ///   nil takes the script's (a freestyle take then has none). It decides which video the take joins (`TakeVideoKey`).
    /// - Parameter reading: what of the script it read, written with the take, so there is never a place to go on from without its video.
    /// - Parameter part: the video it belongs to, as decided when its recording started.
    @discardableResult
    func addTake(
        fileAt url: URL, duration: TimeInterval, script: Script?, camera: CameraSettings, background: BackgroundEffect? = nil,
        delivered: (resolution: VideoResolution?, frameRate: FrameRate?) = (nil, nil), platform: Platform? = nil, reading: TakeReading? = nil,
        part: TakePart? = nil
    ) throws -> Take {
        let platform = platform ?? script?.platform
        let fileName = try repository.storeVideo(from: url)
        var take = Take(
            scriptID: script?.id,
            scriptTitle: script?.displayTitle ?? String(localized: "Freestyle recording"),
            scriptVersion: script?.version,
            number: nextNumber(for: script?.id),
            duration: duration,
            recordedAt: now(),
            fileName: fileName,
            resolution: delivered.resolution ?? camera.resolution,
            frameRate: delivered.frameRate ?? camera.frameRate,
            aspect: camera.aspect,
            platform: platform
        )
        take.scriptReference = script
        take.reading = script == nil ? nil : reading
        take.part = part
        if let background, background.isActive {
            var edit = TakeEdit(sourceDuration: duration, aspect: camera.aspect)
            edit.setBackground(background, for: nil)
            take.edit = edit
        }
        takes.insert(take, at: 0)
        do {
            try save()
        } catch {
            takes.removeAll { $0.id == take.id }
            do {
                try repository.returnVideo(named: fileName, to: url)
                // It comes back under its script and its network (`TakeRecovery`), not as a freestyle recording, and in the frame,
                // quality and background it was recorded with, not the Creator Setup of the next launch.
                TakeRecoveryNote(
                    scriptID: script?.id, scriptVersion: script?.version, platform: platform, aspect: camera.aspect,
                    resolution: delivered.resolution ?? camera.resolution, frameRate: delivered.frameRate ?? camera.frameRate,
                    background: background?.isActive == true ? background : nil, reading: take.reading, part: part
                ).write(for: url)
            } catch {
                logger.error("Could not put the unsaved take's video back: \(error.localizedDescription)")
            }
            throw error
        }
        // The note the recorder wrote when the take started has done its job.
        TakeRecoveryNote.remove(for: url)
        onTakeAdded?(take)
        return take
    }

    /// Moves a video imported from Photos into the library as a take of its own to edit (`TakeOrigin.imported`): no script, no
    /// number to show, its own frame, resolution and frame rate. Nothing learns from it as from a recording. Throws, the
    /// video given back, when the library can't be written.
    @discardableResult
    func importVideo(fileAt url: URL, duration: TimeInterval, uprightSize: CGSize, frameRate: Double) throws -> Take {
        let fileName = try repository.storeVideo(from: url)
        var take = Take(
            scriptID: nil, scriptTitle: String(localized: "Imported video"), scriptVersion: nil, number: nextNumber(for: nil),
            duration: duration, recordedAt: now(), fileName: fileName,
            resolution: VideoResolution.nearest(shortSide: min(uprightSize.width, uprightSize.height)),
            frameRate: FrameRate.nearest(to: frameRate), aspect: AspectRatio.nearest(to: uprightSize), platform: nil
        )
        take.origin = .imported
        takes.insert(take, at: 0)
        do {
            try save()
        } catch {
            takes.removeAll { $0.id == take.id }
            try? repository.returnVideo(named: fileName, to: url)
            throw error
        }
        return take
    }

    /// One best take per video (`TakeVideoKey`): marking a take unmarks the others of its video, never those the script has for another
    /// network. A freestyle take is a video of its own, so it never unmarks other freestyle takes. In a video recorded in parts
    /// (`TakeParts`) each part has its own: only the other tries of the take's part lose theirs.
    /// - Parameter script: the take's script as it is now, for its parts; nil reads the text its takes read.
    func setBest(_ id: UUID, isBest: Bool, script: Script? = nil) {
        guard let target = take(id: id) else { return }
        let key = target.videoKey
        var video = takes.indices.filter { takes[$0].videoKey == key }
        if let parts = TakeParts(video: video.map { takes[$0] }, script: script), parts.isInParts {
            // A video in parts: the star picks among one part's tries. A take with no place in it (its words gone from the script) touches
            // only itself, never the other parts' stars.
            let tries = parts.part(holding: target).map { Set(([$0.take] + $0.tries).map(\.id)) } ?? [target.id]
            video = video.filter { tries.contains(takes[$0].id) }
        }
        // The star settles every take the video has now, whatever the clock says about their dates (`TakeStage.takeAfterStar`).
        let markedAt = max(.now, video.map { takes[$0].recordedAt }.max() ?? .now)
        for index in video {
            takes[index].isBest = isBest && takes[index].id == id
            takes[index].bestMarkedAt = takes[index].isBest ? markedAt : nil
            if takes[index].id == id { takes[index].workedOnAt = markedAt }
        }
        persist()
    }

    /// Quick edit's Done: keeps the recipe, the new length and the Edited mark. The video file is
    /// untouched. Throws when the library couldn't be written: the take keeps the edit in memory (the next save writes
    /// it), but nothing is on disk yet, so Quick edit keeps its draft.
    func applyEdit(_ edit: TakeEdit, to id: UUID) throws {
        guard let index = takes.firstIndex(where: { $0.id == id }) else { return }
        takes[index].edit = edit
        takes[index].duration = edit.editedDuration
        takes[index].isEdited = true
        takes[index].workedOnAt = .now
        try save()
    }

    /// Recognition is source data, not a destructive edit. Repeated exports and editor sessions
    /// reuse it without changing the timeline, caption visibility, or the Edited mark. `others`: the transcripts of the other recordings
    /// the lines were heard in (a video in parts), nil to leave them as they are.
    func cacheCaptions(_ lines: [CaptionCue], transcript: CaptionTranscript?, others: [CaptionTranscript]? = nil, for id: UUID) {
        guard let index = takes.firstIndex(where: { $0.id == id }) else { return }
        var edit = takes[index].edit ?? TakeEdit(sourceDuration: takes[index].duration, aspect: takes[index].aspect)
        guard edit.captions.isEmpty else { return }
        if takes[index].edit == nil {
            edit.captionCollection?.safeMargins = CaptionSafeArea.margins(for: takes[index], aspect: edit.aspect)
            edit.voiceEnhancement = .off
            edit.enhancesVoice = false
        }
        edit.captions = lines
        edit.captionTranscript = transcript
        if let others { edit.sourceTranscripts = others }
        takes[index].edit = edit
        persist()
    }

    /// Saved or shared: it no longer counts as "Not shared".
    func markExported(_ id: UUID) {
        guard let index = takes.firstIndex(where: { $0.id == id }), !takes[index].isExported else { return }
        takes[index].isExported = true
        persist()
    }

    func delete(_ id: UUID) {
        guard let take = take(id: id) else { return }
        deleteVideo(of: take)
        takes.removeAll { $0.id == id }
        persist()
        removeEditFiles(of: take)
    }

    /// A take taken out of the library whose video is still on disk, so "Undo" can bring it back (the review's trash).
    struct RemovedTake: Equatable {
        let take: Take
        let position: Int
        /// The take of its video its edit went on to (`remove(_:keepingEditFor:)`), as it was before; nil when nothing moved.
        var heir: Take?
        /// The deleted take's recording linked into the edit's media, which the moved edit plays.
        var formerTakeFile: String?
    }

    /// Removes a take at once, **keeping its video** until `purge` (Delete with 4 s of Undo).
    func remove(_ id: UUID) -> RemovedTake? {
        guard let index = takes.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = RemovedTake(take: takes[index], position: index)
        takes.remove(at: index)
        persist()
        return removed
    }

    /// Delete on one take of a video in parts (the review's trash): when it held the video's edit, the edit and the draft open on it go on to
    /// another of its takes (`EditHeirChoice`), playing this take's recording where it played, so deleting a try never loses the video's edit.
    /// Anything else is `remove`. Undo puts both takes back as they were.
    /// - Parameter script: the take's script as it is now (`TakeParts`).
    func remove(_ id: UUID, keepingEditFor script: Script?) -> RemovedTake? {
        guard let holder = take(id: id) else { return nil }
        let handed = handOverEdit(of: holder, script: script)
        guard var removed = remove(id) else { return nil }
        removed.heir = handed?.before
        removed.formerTakeFile = handed?.file
        return removed
    }

    /// The edit of `holder` and its draft on the take that inherits them; that take as it was, and the file of `holder`'s recording they play.
    private func handOverEdit(of holder: Take, script: Script?) -> (before: Take, file: String)? {
        let draft = drafts?.draft(for: holder.id)
        guard let going = holder.edit ?? draft?.edit else { return nil }
        let parts = TakeParts(of: holder, among: takes, script: script)
        let isFree = { [drafts] (take: Take) in take.edit == nil && !(drafts?.hasDraft(for: take.id) ?? false) }
        guard let heir = EditHeirChoice.heir(of: holder.id, in: parts, playing: going, isFree: isFree),
              let index = takes.firstIndex(where: { $0.id == heir.id }) else { return nil }
        let file: String
        do {
            file = try EditMediaFiles.link(videoURL(for: holder))
        } catch {
            logger.error("Could not keep the deleted take's recording for its edit: \(error.localizedDescription)")
            return nil
        }
        func moved(_ edit: TakeEdit) -> TakeEdit {
            let source = edit.sources.first { $0.takeID == heir.id }
            var former = ClipSource(
                fileName: file, duration: edit.sourceDuration, title: String(localized: "\(holder.scriptTitle) · Take \(holder.number)"),
                takeID: holder.id
            )
            former.scriptReference = holder.captionScript(current: script)
            return edit.rehomed(heir: source?.id, heirDuration: source?.duration ?? heir.duration, formerTake: former)
        }
        let before = takes[index]
        if let edit = holder.edit {
            takes[index].edit = moved(edit)
            takes[index].isEdited = holder.isEdited
            takes[index].workedOnAt = [holder.workedOnAt, before.workedOnAt].compactMap { $0 }.max()
            takes[index].isExported = holder.isExported || before.isExported
        }
        if let draft, let drafts {
            let kept = QuickEditDraft(takeID: heir.id, edit: moved(draft.edit), playhead: draft.playhead, history: EditHistory(), savedAt: draft.savedAt)
            do { try drafts.save(kept) } catch { logger.error("Could not keep the draft on the take that inherits it: \(error.localizedDescription)") }
        }
        return (before, file)
    }

    /// Undo: the take is back where it was, with its video, and the edit it held back on it.
    func restore(_ removed: RemovedTake) {
        guard !takes.contains(where: { $0.id == removed.take.id }) else { return }
        if let heir = removed.heir, let index = takes.firstIndex(where: { $0.id == heir.id }) {
            takes[index] = heir
            drafts?.discard(takeID: heir.id)
            if let file = removed.formerTakeFile { EditMediaFiles.remove([file]) }
        }
        takes.insert(removed.take, at: min(removed.position, takes.count))
        persist()
        pendingDeletions?.remove([removed.take.fileName])
    }

    /// A deleted take's video waits for its Undo to be out of reach (`purgeAwaiting`), written down meanwhile: Cue ended before that, the next
    /// launch removes it.
    func awaitPurge(_ removed: RemovedTake) {
        awaiting[removed.take.id] = removed
        pendingDeletions?.add([removed.take.fileName])
    }

    /// The Undo of the deleted take `id` is gone (its toast left): its video goes, unless the take came back.
    func purgeAwaiting(_ id: UUID) {
        guard let removed = awaiting.removeValue(forKey: id) else { return }
        purge(removed)
    }

    /// Cue is going to the background, where it may be ended unnoticed: every deleted take still waiting goes now (what iOS cuts short is
    /// written down and finishes at the next launch, `TakeOrphanSweep`). True when one was waiting, so its Undo can be taken away too.
    @discardableResult
    func purgeAwaiting() -> Bool {
        let waiting = awaiting.values
        awaiting = [:]
        for removed in waiting { purge(removed) }
        return !waiting.isEmpty
    }

    /// The Undo is out of reach: the video and what Quick edit added go for good (unless the take came back). A library that couldn't
    /// be written when the take was removed (a full iPhone: the creator deletes takes to make room) is written again now that its
    /// video gave the space back, or the next launch would list a take whose video is gone.
    func purge(_ removed: RemovedTake) {
        guard !takes.contains(where: { $0.id == removed.take.id }) else { return }
        deleteVideo(of: removed.take)
        // What the edit it held names is the heir's now (`remove(_:keepingEditFor:)`).
        let heir = removed.heir.flatMap { take(id: $0.id) }
        var kept = heir?.edit?.mediaFileNames ?? []
        if let heir, let draft = drafts?.draft(for: heir.id) { kept.formUnion(draft.edit.mediaFileNames) }
        removeEditFiles(of: removed.take, keeping: kept)
        saveAgainIfFailed()
    }

    /// A video that couldn't be removed stays written down, for the next launch's sweep.
    private func deleteVideo(of take: Take) {
        do {
            try repository.deleteVideo(named: take.fileName)
            pendingDeletions?.remove([take.fileName])
        } catch {
            pendingDeletions?.add([take.fileName])
            logger.error("Could not delete take video: \(error.localizedDescription)")
        }
    }

    /// What Quick edit added belongs to this take alone: the saved edit's media, and the draft with the media only it names
    /// (B-roll added since the last Done); and what other services keep for it (`takeGone`).
    private func removeEditFiles(of take: Take, keeping kept: Set<String> = []) {
        takeGone?(take)
        var names = take.edit?.mediaFileNames ?? []
        if let drafts {
            names.formUnion(drafts.draft(for: take.id)?.edit.mediaFileNames ?? [])
            drafts.forget(takeID: take.id)
        }
        names.subtract(kept)
        if !names.isEmpty { EditMediaFiles.remove(names) }
    }

    /// "Delete my Cue data", after each take was deleted: the library's whole folder goes, with whatever no take pointed
    /// to and a library that couldn't be read, and an empty one starts.
    func deleteEverything() {
        repository.deleteEverything()
        takes = []
        canSave = true
    }

    // MARK: - Networks

    /// The script moved to another network and these takes followed it (`ScriptRecategorization`): their video is filed there now. Returns
    /// them as they were, for Undo (`restoreNetworks`).
    @discardableResult
    func move(_ ids: Set<UUID>, to platform: Platform) -> [Take] {
        let before = takes.filter { ids.contains($0.id) }
        guard !before.isEmpty else { return [] }
        for index in takes.indices where ids.contains(takes[index].id) { takes[index].platform = platform }
        persist()
        return before
    }

    /// Undo of a move: each take's network and star exactly as they were (what else changed since stays).
    func restoreNetworks(_ before: [Take]) {
        let byID = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = false
        for index in takes.indices {
            guard let old = byID[takes[index].id] else { continue }
            takes[index].platform = old.platform
            takes[index].isBest = old.isBest
            takes[index].bestMarkedAt = old.bestMarkedAt
            changed = true
        }
        if changed { persist() }
    }

    /// The one-time move to every take knowing its network (`TakePlatformMigration`). Returns how many changed.
    @discardableResult
    func adoptScriptNetworks(_ scriptPlatform: (UUID) -> Platform?) -> Int {
        let migrated = TakePlatformMigration.migrated(takes, scriptPlatform: scriptPlatform)
        guard migrated.changed > 0 else { return 0 }
        takes = migrated.takes
        persist()
        return migrated.changed
    }

    /// The one-time repair of take titles (`ScriptTitle.repaired(takeTitle:)`): a take still named as its repaired script was takes the script's
    /// new title; any other is repaired by the same rule, in its script's language (`language`). Returns how many changed.
    @discardableResult
    func repairTitles(renamed: [(id: UUID, old: String, new: String)], language: (Take) -> CueLanguage?) -> Int {
        var changed = 0
        for index in takes.indices {
            let take = takes[index]
            let renamedScript = renamed.first { $0.id == take.scriptID && $0.old == take.scriptTitle }
            guard let title = renamedScript?.new ?? ScriptTitle.repaired(takeTitle: take.scriptTitle, language: language(take)),
                  title != take.scriptTitle else { continue }
            takes[index].scriptTitle = title
            changed += 1
        }
        if changed > 0 { persist() }
        return changed
    }

    /// Keeps take titles in step when a script is renamed.
    func renameScript(_ scriptID: UUID, to title: String) {
        var changed = false
        for index in takes.indices where takes[index].scriptID == scriptID && takes[index].scriptTitle != title {
            takes[index].scriptTitle = title
            changed = true
        }
        if changed { persist() }
    }

    private func persist() {
        do {
            try save()
        } catch {
            logger.error("Could not save takes: \(error.localizedDescription)")
        }
    }

    /// Writes the library. One that couldn't be read isn't written over: what changed stays in memory and is saved
    /// with what's on disk once it can be read (`reloadIfUnread`), so that's no failure. Throws when the write fails.
    private func save() throws {
        reloadIfUnread()
        guard canSave else {
            logger.error("Not saving takes: the library on disk still can't be read")
            return
        }
        do {
            try repository.saveTakes(takes)
            if saveFailed { saveFailed = false }
        } catch {
            saveFailed = true
            throw error
        }
    }

    /// Writes what a failed save left only in memory.
    func saveAgainIfFailed() {
        guard saveFailed else { return }
        persist()
    }
}
