//
//  ScriptLibraryService.swift
//  Cue Studio
//

import Foundation
import os

/// The creator's scripts and folders. The only owner of script data: screens read from it and
/// call its actions, and it persists after every change.
@MainActor
@Observable
final class ScriptLibraryService {
    /// Most recently edited first.
    private(set) var scripts: [Script] = []
    private(set) var folders: [String] = []
    private(set) var hasLoaded = false
    /// The last write failed (the iPhone full): what changed is only in memory until a save works, the next change's or
    /// `saveAgainIfFailed` when Cue comes back to the front. The app says so (`RootView`).
    private(set) var saveFailed = false
    /// False when the library on disk couldn't be read: writing would replace it with what's in memory.
    @ObservationIgnored private var canSave = true
    /// The library on disk was read (a locked iPhone at launch can keep it from being read until later).
    var isRead: Bool { canSave }

    private let repository: ScriptRepository
    private let now: () -> Date
    private let logger = Logger(subsystem: "studio.cue", category: "ScriptLibrary")

    init(repository: ScriptRepository = LocalScriptRepository(), now: @escaping () -> Date = Date.init) {
        self.repository = repository
        self.now = now
    }

    // MARK: - Loading

    func load() {
        do {
            let snapshot = try repository.load()
            scripts = Self.withoutUnwrittenDrafts(snapshot.scripts).sorted { $0.updatedAt > $1.updatedAt }
            folders = snapshot.folders
            canSave = true
        } catch {
            // The library is there but couldn't be read (its file is protected while the iPhone is locked, and Cue can wake in
            // the background): saving now would write an empty library over it. Nothing is saved until it is read
            // (`reloadIfUnread`).
            canSave = false
            logger.error("Could not load scripts: \(error.localizedDescription)")
        }
        hasLoaded = true
    }

    /// The library couldn't be read at launch: read it again now, keeping the scripts and folders made since (they win over
    /// the disk's), so nothing made meanwhile is lost and saving can go on.
    func reloadIfUnread() {
        guard !canSave, let saved = try? repository.load() else { return }
        let made = Set(scripts.map(\.id))
        let past = Self.withoutUnwrittenDrafts(saved.scripts.filter { !made.contains($0.id) })
        scripts = (scripts + past).sorted { $0.updatedAt > $1.updatedAt }
        folders = saved.folders + folders.filter { !saved.folders.contains($0) }
        canSave = true
        logger.notice("Scripts read after all: \(saved.scripts.count) on disk, \(made.count) made meanwhile")
    }

    /// A past session's script the AI never got to write (Cue closed during the star) is an empty "Untitled script" nobody made: it goes.
    /// One that has words (it can't, but) only stops waiting. Saved again with the next change.
    private static func withoutUnwrittenDrafts(_ scripts: [Script]) -> [Script] {
        scripts.compactMap { script in
            guard script.awaitsDraft else { return script }
            guard !script.isEmpty || !script.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            var kept = script
            kept.awaitsDraft = false
            return kept
        }
    }

    func script(id: UUID?) -> Script? {
        guard let id else { return nil }
        return scripts.first { $0.id == id }
    }

    // MARK: - Scripts

    @discardableResult
    func create(
        title: String, text: String, platform: Platform, type: ScriptType? = nil, folder: String? = nil,
        factCheck: Bool = false, language: CueLanguage? = nil, comment: ScriptComment? = nil, isFinished: Bool? = nil,
        awaitsDraft: Bool = false, draftedBy: ScriptEngine? = nil, brand: BrandBrief? = nil
    ) -> Script {
        let date = now()
        var script = Script(
            title: title, text: text, platform: platform, type: type,
            folder: folder, createdAt: date, updatedAt: date, factCheck: factCheck, language: language, comment: comment,
            isFinished: isFinished
        )
        script.awaitsDraft = awaitsDraft
        script.draftedBy = draftedBy
        script.brand = brand
        scripts.insert(script, at: 0)
        persist()
        return script
    }

    /// Applies a change and moves the script to the top as the last edited.
    func update(_ id: UUID, _ change: (inout Script) -> Void) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        var script = scripts[index]
        change(&script)
        script.id = id
        script.updatedAt = now()
        scripts.remove(at: index)
        scripts.insert(script, at: 0)
        persist()
    }

    /// "I checked" on the fact-check reminder: the creator reviewed the claims of the text as it is now, recorded with its version and the
    /// date (`FactReview`). Not an edit, so the order stays the same.
    func markFactChecked(_ id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }), scripts[index].factCheck else { return }
        scripts[index].factCheck = false
        scripts[index].factReview = FactReview(text: scripts[index].text, version: scripts[index].version, date: now())
        persist()
    }

    /// An AI rewrite changed the words of a script whose claims were reviewed: what was reviewed is no longer what is there, so the
    /// reminder comes back. A script that never needed checking stays as it was.
    func flagForFactCheckAfterRewrite(_ id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }), let review = scripts[index].factReview, !scripts[index].factCheck,
              !review.covers(scripts[index].text) else { return }
        scripts[index].factCheck = true
        persist()
    }

    /// An Undo put back the very words that were reviewed: the reminder goes again.
    func clearFactCheckIfReviewed(_ id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }), scripts[index].factCheck,
              scripts[index].factReview?.covers(scripts[index].text) == true else { return }
        scripts[index].factCheck = false
        persist()
    }

    /// The language the script is written in (nil: auto-detect). Not an edit: the text, version
    /// and order stay as they are.
    func setLanguage(_ language: CueLanguage?, of id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }), scripts[index].language != language else { return }
        scripts[index].language = language
        persist()
    }

    /// The topic a script belongs to (`OnboardingTopic.id`; empty is "no topic"). Not an edit: the order stays.
    func setTopic(_ topic: String?, of id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }), scripts[index].topic != topic else { return }
        scripts[index].topic = topic
        persist()
    }

    /// Done / "Use this script" / the AI delivering a complete script (`true`), or leaving after an edit without Done
    /// (`false`). Not an edit: the text, version and order stay as they are. Whether the script reads as RECORDED
    /// depends on its takes, never on this (`ScriptState`).
    func setFinished(_ finished: Bool, of id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }), scripts[index].isFinished != finished else { return }
        scripts[index].isFinished = finished
        persist()
    }

    /// Gone for good: what the creator deletes has only the toast's Undo (owner, 31/10/2026: no Recently deleted).
    func delete(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        scripts.removeAll { ids.contains($0.id) }
        persist()
    }

    /// Puts back what "Delete" took out, with its Undo: the scripts return exactly as they were, in their place by date.
    func restore(_ restored: [Script]) {
        let missing = restored.filter { script in !scripts.contains { $0.id == script.id } }
        guard !missing.isEmpty else { return }
        scripts = (scripts + missing).sorted { $0.updatedAt > $1.updatedAt }
        persist()
    }

    /// Copies start over at version 1 and are placed on top.
    @discardableResult
    func duplicate(_ ids: Set<UUID>) -> [Script] {
        let date = now()
        let copies = scripts.filter { ids.contains($0.id) }.map { original in
            var copy = original
            copy.id = UUID()
            copy.title = String(localized: "\(original.displayTitle) (copy)")
            copy.version = 1
            copy.createdAt = date
            copy.updatedAt = date
            return copy
        }
        scripts.insert(contentsOf: copies, at: 0)
        persist()
        return copies
    }

    // MARK: - Folders

    /// Creates a folder and returns its name, or nil when the name is empty or taken.
    @discardableResult
    func createFolder(named name: String) -> String? {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty,
              !folders.contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame })
        else { return nil }
        folders.append(cleaned)
        persist()
        return cleaned
    }

    /// Moving does not count as an edit, so the order stays the same.
    func move(_ ids: Set<UUID>, toFolder folder: String?) {
        for index in scripts.indices where ids.contains(scripts[index].id) {
            scripts[index].folder = folder
        }
        persist()
    }

    /// A folder taken away, so "Undo" can put it back where it was, with its scripts.
    struct RemovedFolder: Equatable {
        let name: String
        let position: Int
        let scriptIDs: Set<UUID>
    }

    /// Deletes the folder; its scripts stay (out of any folder).
    @discardableResult
    func deleteFolder(_ name: String) -> RemovedFolder? {
        guard let position = folders.firstIndex(of: name) else { return nil }
        let removed = RemovedFolder(name: name, position: position, scriptIDs: Set(scripts.filter { $0.folder == name }.map(\.id)))
        folders.remove(at: position)
        for index in scripts.indices where scripts[index].folder == name {
            scripts[index].folder = nil
        }
        persist()
        return removed
    }

    /// Undo: the folder is back where it was, with the scripts it held (unless one was moved elsewhere since).
    func restoreFolder(_ removed: RemovedFolder) {
        guard !folders.contains(removed.name) else { return }
        folders.insert(removed.name, at: min(removed.position, folders.count))
        for index in scripts.indices where removed.scriptIDs.contains(scripts[index].id) && scripts[index].folder == nil {
            scripts[index].folder = removed.name
        }
        persist()
    }

    /// "Delete my Cue data": every folder, and the copies of a damaged library set aside while loading.
    func deleteFoldersAndKeptCopies() {
        folders = []
        persist()
        repository.deleteKeptCopies()
    }

    // MARK: - Repairs

    /// The one-time repair of titles saved as more than one line or with a translation's language glued on (`ScriptTitle.repaired`): only the
    /// title (and an empty page), never the date or the place in the list. Returns the old and new title of each script it changed.
    @discardableResult
    func repairTitles() -> [(id: UUID, old: String, new: String)] {
        var changed: [(id: UUID, old: String, new: String)] = []
        for index in scripts.indices {
            guard let fixed = ScriptTitle.repaired(scripts[index]) else { continue }
            changed.append((scripts[index].id, scripts[index].title, fixed.title))
            scripts[index] = fixed
        }
        if !changed.isEmpty { persist() }
        return changed
    }

    // MARK: - Persistence

    private func persist() {
        reloadIfUnread()
        guard canSave else {
            logger.error("Not saving scripts: the library on disk still can't be read")
            return
        }
        do {
            try repository.save(ScriptLibrarySnapshot(scripts: scripts, folders: folders))
            if saveFailed { saveFailed = false }
        } catch {
            logger.error("Could not save scripts: \(error.localizedDescription)")
            saveFailed = true
        }
    }

    /// Writes what a failed save left only in memory.
    func saveAgainIfFailed() {
        guard saveFailed else { return }
        persist()
    }
}
