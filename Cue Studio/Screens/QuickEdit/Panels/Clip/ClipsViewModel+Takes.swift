//
//  ClipsViewModel+Takes.swift
//  Cue Studio
//

import Foundation

/// Other takes of the library as clips, one ("+" › Your takes) or several at once: their files brought into the edit's media, and
/// all of them put in as one undo step.
extension ClipsViewModel {
    /// Takes brought into the edit's media, ready to go in.
    struct BroughtTakes {
        /// In the order asked for, without the ones that failed.
        var clips: [ClipInsertion] = []
        /// Takes whose recording can't be read or linked, and why.
        var failures: [(take: Take, error: any Error)] = []
    }

    /// The whole recording of each take, with the script it read and the background it was recorded with; never the cuts, captions or
    /// looks of the take's own edit. One that fails doesn't stop the others. Nothing is brought in once the editor closed.
    func bring(_ chosen: [Take]) async -> BroughtTakes {
        // The files are read at the same time: one after the other, ten takes would be ten waits.
        let reads = chosen.map { take in
            let file = takes.videoURL(for: take)
            return (take: take, length: Task { [editing] in try await editing.sourceDuration(ofVideoAt: file) })
        }
        var lengths: [(take: Take, length: Result<TimeInterval, any Error>)] = []
        for read in reads { lengths.append((read.take, await read.length.result)) }
        var brought = BroughtTakes()
        // Nothing waits from here on, so what is linked is always in `importedFiles`, which closing the editor clears.
        guard !isClosed else { return brought }
        for (take, length) in lengths {
            do {
                brought.clips.append(try clip(from: take, duration: length.get()))
            } catch {
                brought.failures.append((take, error))
            }
        }
        return brought
    }

    /// Puts `clips` in as one undo step (`TakeEdit.insertClips`).
    @discardableResult
    func insert(_ clips: [ClipInsertion]) -> [UUID?] {
        var next = edit
        let ids = next.insertClips(clips)
        if ids.contains(where: { $0 != nil }) { commit(EditSnapshot(next)) }
        return ids
    }

    private func clip(from take: Take, duration: TimeInterval) throws -> ClipInsertion {
        let name = try EditMediaFiles.link(takes.videoURL(for: take))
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
        return ClipInsertion(source: source, background: background)
    }
}
